-- F5-07: promoción automática de la lista de espera. Criterio del plan: al
-- liberarse un cupo, el primero de la lista pasa a reservado (saltando a quien
-- no pueda reservar) y recibe aviso.
--
-- * privado.validar_reserva(sesion, atleta, revisar_cupo): las reglas para
--   reservar, en un solo lugar. Las usan reservar_clase(), unirse_lista_espera()
--   y la promoción, en el mismo orden de siempre (el primer error que
--   encuentra es el que ve el atleta). Devuelve la membresía del día (vacía
--   para el staff, que entrena sin plan).
-- * privado.promover_lista(sesion): con la sesión bloqueada, mientras haya
--   cupo recorre la fila por orden de llegada. Quien cumple las reglas pasa a
--   'reservada' con origen 'lista_espera' (descuenta su clase si es de
--   paquete y sale de sus otras listas de ese día). Quien ya no puede reservar
--   (por ejemplo, se quedó sin clases o lo penalizaron) se salta y sigue en la
--   fila. Solo promueve antes del corte de reservas: después ya no hay tiempo
--   de avisar.
-- * Se dispara sola: cuando una reserva deja de ocupar su lugar (cancelar a
--   tiempo, a nombre del atleta) y cuando el admin sube el cupo de la sesión.
-- * El aviso: la reserva queda con origen 'lista_espera' y en_espera_desde
--   con la hora en que llegó a la fila, y la app lo muestra en Reservas. El
--   correo llega con las notificaciones (fase 6).

create function privado.validar_reserva(p_sesion public.sesiones, p_atleta public.miembros, p_revisar_cupo boolean)
returns public.membresias
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_membresia public.membresias;
  v_previa public.reservas;
  v_semana int;
  v_lunes date;
  v_ocupados int;
begin
  -- La cuenta y el perfil.
  if p_atleta.estado <> 'activo' then
    perform privado.rechazar('cuenta_no_activa', 'La cuenta no está activa');
  end if;
  if cardinality(privado.faltantes_perfil(p_atleta.id)) > 0 then
    perform privado.rechazar('perfil_incompleto', 'Falta completar el perfil');
  end if;

  -- La sesión y la hora.
  if p_sesion.estado <> 'programada' then
    perform privado.rechazar('sesion_cancelada', 'La clase está cancelada');
  end if;
  if now() > p_sesion.inicia_en - make_interval(mins => privado.regla_gym(p_sesion.gym_id, 'corte_reserva_min', 15)) then
    perform privado.rechazar('cerrada', 'Las reservas de esta clase ya cerraron');
  end if;
  if p_sesion.fecha_local > privado.ultimo_dia_reservable(p_sesion.gym_id) then
    perform privado.rechazar('fuera_de_ventana', 'Esa semana todavía no abre');
  end if;

  -- Ya la tenía.
  select * into v_previa from public.reservas r
  where r.sesion_id = p_sesion.id and r.miembro_id = p_atleta.id;
  if found and privado.reserva_ocupa(v_previa.estado) then
    perform privado.rechazar('ya_reservada', 'Ya tienes esta clase reservada');
  end if;

  -- La membresía de ese día (el staff entrena sin plan).
  if not p_atleta.roles && array['coach', 'admin'] then
    select * into v_membresia from public.membresias m
    where m.miembro_id = p_atleta.id and m.estado = 'vigente'
      and m.inicio <= p_sesion.fecha_local and m.fin >= p_sesion.fecha_local
    limit 1;
    if not found then
      perform privado.rechazar('sin_plan', 'No hay una membresía vigente para ese día');
    end if;
    if exists (
      select 1 from public.congelamientos k
      where k.membresia_id = v_membresia.id and k.anulado_en is null
        and k.inicio <= p_sesion.fecha_local and k.inicio + k.dias - 1 >= p_sesion.fecha_local
    ) then
      perform privado.rechazar('congelada', 'La membresía está congelada ese día');
    end if;
    if cardinality(v_membresia.tipos_clase_ids) > 0
       and not p_sesion.tipo_clase_id = any (v_membresia.tipos_clase_ids) then
      perform privado.rechazar('tipo_no_permitido', 'El plan no incluye este tipo de clase');
    end if;
  end if;

  -- Penalización por no-show: no reserva durante ese día.
  if exists (
    select 1 from public.penalizaciones p
    where p.miembro_id = p_atleta.id and p.levantada_en is null
      and p.fecha = privado.hoy(p_sesion.gym_id)
  ) then
    perform privado.rechazar('penalizado', 'Hoy no puedes reservar por una falta sin aviso');
  end if;

  -- Una por día.
  if exists (
    select 1 from public.reservas r
    where r.miembro_id = p_atleta.id and r.fecha_local = p_sesion.fecha_local
      and privado.reserva_ocupa(r.estado)
  ) then
    perform privado.rechazar('ya_reservo_dia', 'Ya tienes una clase ese día');
  end if;

  -- Límite del plan.
  if v_membresia.tipo_limite = 'por_semana' then
    v_lunes := p_sesion.fecha_local - (extract(isodow from p_sesion.fecha_local)::int - 1);
    select count(*) into v_semana from public.reservas r
    where r.miembro_id = p_atleta.id and privado.reserva_ocupa(r.estado)
      and r.fecha_local between v_lunes and v_lunes + 6;
    if v_semana >= v_membresia.clases_por_semana then
      perform privado.rechazar('limite_semanal', 'Ya usaste las clases de tu plan esa semana');
    end if;
  elsif v_membresia.tipo_limite = 'paquete' and v_membresia.clases_restantes < 1 then
    perform privado.rechazar('sin_clases', 'No te quedan clases en el paquete');
  end if;

  -- Cupo (quien llama ya bloqueó la sesión).
  if p_revisar_cupo then
    select count(*) into v_ocupados from public.reservas r
    where r.sesion_id = p_sesion.id and privado.reserva_ocupa(r.estado);
    if v_ocupados >= p_sesion.cupo then
      perform privado.rechazar('llena', 'La clase está llena');
    end if;
  end if;

  return v_membresia;
end;
$$;

revoke all on function privado.validar_reserva(public.sesiones, public.miembros, boolean) from public, anon, authenticated;

-- Al reservar, sale de sus listas de espera de ese día (F5-06).
create function privado.salir_de_listas_del_dia(p_reserva_id uuid, p_por uuid)
returns void
language sql
volatile
security definer
set search_path = ''
as $$
  update public.reservas o
  set estado = 'cancelada', cancelada_en = now(), cancelada_por = p_por
  from public.reservas r
  where r.id = p_reserva_id
    and o.miembro_id = r.miembro_id and o.fecha_local = r.fecha_local
    and o.estado = 'en_espera' and o.id <> r.id;
$$;

revoke all on function privado.salir_de_listas_del_dia(uuid, uuid) from public, anon, authenticated;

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

-- ---------------------------------------------------------------------------
-- La promoción
-- ---------------------------------------------------------------------------

create function privado.promover_lista(p_sesion_id uuid)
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

  for v_espera in
    select * from public.reservas r
    where r.sesion_id = p_sesion_id and r.estado = 'en_espera'
    order by r.en_espera_desde, r.id
    for update
  loop
    select count(*) into v_ocupados from public.reservas r
    where r.sesion_id = p_sesion_id and privado.reserva_ocupa(r.estado);
    exit when v_ocupados >= v_sesion.cupo;

    select * into v_atleta from public.miembros where id = v_espera.miembro_id;
    begin
      v_membresia := privado.validar_reserva(v_sesion, v_atleta, true);
    exception when sqlstate 'P0001' then
      continue; -- ya no puede reservar: se salta y sigue en la fila
    end;

    update public.reservas
    set estado = 'reservada', origen = 'lista_espera', reservada_por = null, membresia_id = v_membresia.id,
        creado_en = now(), desconto_clase = coalesce(v_membresia.tipo_limite = 'paquete', false)
    where id = v_espera.id;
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

revoke all on function privado.promover_lista(uuid) from public, anon, authenticated;

-- Una reserva soltó su lugar.
create function privado.promover_al_liberar()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform privado.promover_lista(new.sesion_id);
  return null;
end;
$$;

revoke all on function privado.promover_al_liberar() from public, anon, authenticated;

create trigger reservas_promover_lista
after update of estado on public.reservas
for each row
when (old.estado = 'reservada' and new.estado in ('cancelada', 'en_espera'))
execute function privado.promover_al_liberar();

-- El admin subió el cupo.
create function privado.promover_al_subir_cupo()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform privado.promover_lista(new.id);
  return null;
end;
$$;

revoke all on function privado.promover_al_subir_cupo() from public, anon, authenticated;

create trigger sesiones_promover_lista
after update of cupo on public.sesiones
for each row
when (new.cupo > old.cupo)
execute function privado.promover_al_subir_cupo();
