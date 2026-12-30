-- F5-10: idempotencia en la promoción desde la lista de espera. Criterio del
-- plan: dos cancelaciones simultáneas no promueven dos veces a la misma
-- persona.
--
-- Dentro de una clase ya se cumplía: la promoción bloquea la sesión, así que
-- dos cancelaciones de la misma clase se turnan y la segunda ve a la persona
-- ya reservada. Faltaba el caso entre clases: alguien espera en dos clases del
-- mismo día y se libera un lugar en las dos a la vez (o reserva una mientras
-- la otra lo promueve). Cada transacción bloqueaba solo su sesión, y las dos
-- podían querer a la misma persona: una cancelación fallaba por la regla de
-- una clase por día o por un bloqueo mutuo.
--
-- * privado.bloquear_atleta(miembro): un candado por atleta (advisory lock de
--   la transacción). reservar_clase() y unirse_lista_espera() lo esperan,
--   siempre después del candado de la sesión.
-- * La promoción lee la fila sin bloquearla y, por cada candidato, INTENTA su
--   candado sin esperar: si otra operación lo tiene (otra clase lo está
--   promoviendo, o él está reservando), lo salta y sigue con el siguiente. Así
--   dos promociones nunca se esperan una a la otra. Con el candado, vuelve a
--   revisar que siga en la fila antes de reservarle.
-- * Red de seguridad: si aun así choca con la regla de una clase por día, se
--   salta a esa persona en vez de hacer fallar la cancelación de otro.

create function privado.bloquear_atleta(p_miembro_id uuid)
returns void
language sql
volatile
security definer
set search_path = ''
as $$
  select pg_advisory_xact_lock(hashtextextended('atleta:' || p_miembro_id::text, 0));
$$;

revoke all on function privado.bloquear_atleta(uuid) from public, anon, authenticated;

create function privado.intentar_bloquear_atleta(p_miembro_id uuid)
returns boolean
language sql
volatile
security definer
set search_path = ''
as $$
  select pg_try_advisory_xact_lock(hashtextextended('atleta:' || p_miembro_id::text, 0));
$$;

revoke all on function privado.intentar_bloquear_atleta(uuid) from public, anon, authenticated;

create or replace function public.reservar_clase(p_sesion_id uuid, p_miembro_id uuid default null)
returns uuid
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_sesion public.sesiones;
  v_yo uuid;
  v_atleta public.miembros;
  v_membresia public.membresias;
  v_previa public.reservas;
  v_origen text := 'atleta';
  v_id uuid;
begin
  -- F3-06: la fila de la sesión queda bloqueada hasta el final de la
  -- transacción; dos reservas del último cupo se esperan una a la otra.
  select * into v_sesion from public.sesiones s where s.id = p_sesion_id for update;
  if not found then
    raise exception 'La sesión no existe' using errcode = '42501';
  end if;

  v_yo := privado.mi_miembro(v_sesion.gym_id);
  if v_yo is null then
    raise exception 'No eres miembro de este gym' using errcode = '42501';
  end if;

  -- A nombre de otro: solo coach o admin, y las reglas son las del atleta.
  if p_miembro_id is not null and p_miembro_id <> v_yo then
    if not privado.soy_staff(v_sesion.gym_id) then
      raise exception 'Solo coach o admin reservan a nombre de otro' using errcode = '42501';
    end if;
    v_origen := 'coach';
  end if;

  select * into v_atleta from public.miembros m
  where m.gym_id = v_sesion.gym_id and m.id = coalesce(p_miembro_id, v_yo);
  if not found then
    raise exception 'El atleta no es de este gym' using errcode = '42501';
  end if;

  -- F5-10: una sola operación a la vez por atleta (ver privado.bloquear_atleta).
  perform privado.bloquear_atleta(v_atleta.id);
  v_membresia := privado.validar_reserva(v_sesion, v_atleta, true);

  -- Reservar (o volver a reservar una que se había cancelado o estaba en espera).
  select * into v_previa from public.reservas r
  where r.sesion_id = v_sesion.id and r.miembro_id = v_atleta.id;
  if v_previa.id is not null then
    update public.reservas
    set estado = 'reservada', membresia_id = v_membresia.id, origen = v_origen, reservada_por = v_yo,
        creado_en = now(), cancelada_en = null, cancelada_por = null, en_espera_desde = null,
        desconto_clase = coalesce(v_membresia.tipo_limite = 'paquete', false)
    where id = v_previa.id
    returning id into v_id;
  else
    insert into public.reservas (
      gym_id, sesion_id, miembro_id, membresia_id, fecha_local, origen, reservada_por, desconto_clase
    )
    values (
      v_sesion.gym_id, v_sesion.id, v_atleta.id, v_membresia.id, v_sesion.fecha_local, v_origen, v_yo,
      coalesce(v_membresia.tipo_limite = 'paquete', false)
    )
    returning id into v_id;
  end if;

  if v_membresia.tipo_limite = 'paquete' then
    update public.membresias set clases_restantes = clases_restantes - 1 where id = v_membresia.id;
  end if;

  perform privado.salir_de_listas_del_dia(v_id, v_yo);

  if v_origen <> 'atleta' then
    perform privado.auditar(v_sesion.gym_id, 'reservar_a_nombre', 'reservas', v_id, null,
      jsonb_build_object('sesion_id', v_sesion.id, 'miembro_id', v_atleta.id));
  end if;

  return v_id;
end;
$$;

create or replace function public.unirse_lista_espera(p_sesion_id uuid)
returns uuid
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_sesion public.sesiones;
  v_atleta public.miembros;
  v_membresia public.membresias;
  v_previa public.reservas;
  v_ocupados int;
  v_id uuid;
begin
  -- Mismo orden de bloqueo que reservar_clase: primero la sesión.
  select * into v_sesion from public.sesiones s where s.id = p_sesion_id for update;
  if not found then
    raise exception 'La sesión no existe' using errcode = '42501';
  end if;
  select * into v_atleta from public.miembros m
  where m.gym_id = v_sesion.gym_id and m.id = privado.mi_miembro(v_sesion.gym_id);
  if not found then
    raise exception 'No eres miembro de este gym' using errcode = '42501';
  end if;

  perform privado.bloquear_atleta(v_atleta.id);

  select * into v_previa from public.reservas r
  where r.sesion_id = v_sesion.id and r.miembro_id = v_atleta.id;
  if found and v_previa.estado = 'en_espera' then
    return v_previa.id; -- ya estaba: un segundo clic no hace nada
  end if;

  v_membresia := privado.validar_reserva(v_sesion, v_atleta, false);

  -- Solo con la clase llena: si hay lugar, se reserva.
  select count(*) into v_ocupados from public.reservas r
  where r.sesion_id = v_sesion.id and privado.reserva_ocupa(r.estado);
  if v_ocupados < v_sesion.cupo then
    perform privado.rechazar('hay_cupo', 'Todavía hay lugar: reserva la clase');
  end if;

  -- La hora real de llegada (no la de la transacción) da el orden de la fila.
  if v_previa.id is not null then
    update public.reservas
    set estado = 'en_espera', en_espera_desde = clock_timestamp(), membresia_id = v_membresia.id, origen = 'atleta',
        reservada_por = v_atleta.id, creado_en = now(), cancelada_en = null, cancelada_por = null,
        desconto_clase = false
    where id = v_previa.id
    returning id into v_id;
  else
    insert into public.reservas (
      gym_id, sesion_id, miembro_id, membresia_id, fecha_local, estado, en_espera_desde, origen, reservada_por
    )
    values (
      v_sesion.gym_id, v_sesion.id, v_atleta.id, v_membresia.id, v_sesion.fecha_local, 'en_espera', clock_timestamp(),
      'atleta', v_atleta.id
    )
    returning id into v_id;
  end if;

  return v_id;
end;
$$;

create or replace function privado.promover_lista(p_sesion_id uuid)
returns int
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_sesion public.sesiones;
  v_espera public.reservas;
  v_atleta public.miembros;
  v_membresia public.membresias;
  v_ocupados int;
  v_promovidos int := 0;
begin
  select * into v_sesion from public.sesiones where id = p_sesion_id for update;
  if not found or v_sesion.estado <> 'programada'
     or now() > v_sesion.inicia_en - make_interval(mins => privado.regla_gym(v_sesion.gym_id, 'corte_reserva_min', 15)) then
    return 0;
  end if;

  -- La fila se lee sin bloquearla: la sesión ya está bloqueada, y cada
  -- candidato se vuelve a leer después de tomar su candado de atleta.
  for v_espera in
    select * from public.reservas r
    where r.sesion_id = p_sesion_id and r.estado = 'en_espera'
    order by r.en_espera_desde, r.id
  loop
    select count(*) into v_ocupados from public.reservas r
    where r.sesion_id = p_sesion_id and privado.reserva_ocupa(r.estado);
    exit when v_ocupados >= v_sesion.cupo;

    -- F5-10: si otra operación lo tiene (otra clase lo promueve o él está
    -- reservando), se salta. Si no, se revisa otra vez que siga en la fila.
    if not privado.intentar_bloquear_atleta(v_espera.miembro_id) then
      continue;
    end if;
    perform 1 from public.reservas r where r.id = v_espera.id and r.estado = 'en_espera' for update;
    if not found then
      continue; -- ya salió de la fila (reservó otra clase ese día)
    end if;

    select * into v_atleta from public.miembros where id = v_espera.miembro_id;
    begin
      v_membresia := privado.validar_reserva(v_sesion, v_atleta, true);
      update public.reservas
      set estado = 'reservada', origen = 'lista_espera', reservada_por = null, membresia_id = v_membresia.id,
          creado_en = now(), desconto_clase = coalesce(v_membresia.tipo_limite = 'paquete', false)
      where id = v_espera.id;
    exception
      when sqlstate 'P0001' then
        continue; -- ya no puede reservar: se salta y sigue en la fila
      when unique_violation then
        continue; -- red de seguridad: ya tiene otra clase ese día
    end;
    if v_membresia.tipo_limite = 'paquete' then
      update public.membresias set clases_restantes = clases_restantes - 1 where id = v_membresia.id;
    end if;
    perform privado.salir_de_listas_del_dia(v_espera.id, null);

    perform privado.auditar(v_sesion.gym_id, 'promover_lista_espera', 'reservas', v_espera.id,
      jsonb_build_object('estado', 'en_espera'), jsonb_build_object('estado', 'reservada'));
    v_promovidos := v_promovidos + 1;
  end loop;

  return v_promovidos;
end;
$$;
