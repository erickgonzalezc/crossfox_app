-- F5-06: lista de espera. Criterio del plan: el botón cambia a lista de espera
-- cuando no hay cupo.
--
-- Decisión del dueño del gym (2026-12-29): la lista de espera es opcional. Si
-- el atleta está en la lista de una clase y reserva otra de ese día que sí
-- tiene lugar, sale de la lista sola, sin afectar nada más.
--
-- * unirse_lista_espera(sesion): solo con la clase llena y con las mismas
--   reglas que reservar (cuenta, perfil, plan, penalización, una clase por día,
--   límites del plan y el corte), para que el día que se libere un lugar
--   (F5-07) la reserva pueda pasar. No descuenta clases del paquete.
-- * Salir: cancelar_reserva() ya suelta un lugar en la lista hasta que empiece
--   la clase (F3-05).
-- * reservar_clase(): al reservar, el atleta sale de sus listas de espera de
--   ese día. Una reserva en espera no ocupa cupo ni cuenta como la clase del
--   día (privado.reserva_ocupa).
-- * lista_espera_sesiones(gym, desde, hasta): cuántos esperan en cada clase y
--   el lugar del que consulta, sin mostrar quiénes son.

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
  v_corte int;
  v_ocupados int;
  v_semana int;
  v_lunes date;
  v_id uuid;
  v_staff boolean;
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

  -- La cuenta y el perfil.
  if v_atleta.estado <> 'activo' then
    perform privado.rechazar('cuenta_no_activa', 'La cuenta no está activa');
  end if;
  if cardinality(privado.faltantes_perfil(v_atleta.id)) > 0 then
    perform privado.rechazar('perfil_incompleto', 'Falta completar el perfil');
  end if;

  -- La sesión y la hora.
  if v_sesion.estado <> 'programada' then
    perform privado.rechazar('sesion_cancelada', 'La clase está cancelada');
  end if;
  v_corte := privado.regla_gym(v_sesion.gym_id, 'corte_reserva_min', 15);
  if now() > v_sesion.inicia_en - make_interval(mins => v_corte) then
    perform privado.rechazar('cerrada', 'Las reservas de esta clase ya cerraron');
  end if;
  if v_sesion.fecha_local > privado.ultimo_dia_reservable(v_sesion.gym_id) then
    perform privado.rechazar('fuera_de_ventana', 'Esa semana todavía no abre');
  end if;

  -- Ya la tenía: la misma reserva (un segundo clic no duplica).
  select * into v_previa from public.reservas r
  where r.sesion_id = v_sesion.id and r.miembro_id = v_atleta.id;
  if found and privado.reserva_ocupa(v_previa.estado) then
    perform privado.rechazar('ya_reservada', 'Ya tienes esta clase reservada');
  end if;

  -- El staff (coach o admin) entrena sin plan: sin membresía ni límites.
  v_staff := v_atleta.roles && array['coach', 'admin'];

  -- La membresía de ese día.
  if not v_staff then
    select * into v_membresia from public.membresias m
    where m.miembro_id = v_atleta.id and m.estado = 'vigente'
      and m.inicio <= v_sesion.fecha_local and m.fin >= v_sesion.fecha_local
    limit 1;
    if not found then
      perform privado.rechazar('sin_plan', 'No hay una membresía vigente para ese día');
    end if;
    if exists (
      select 1 from public.congelamientos k
      where k.membresia_id = v_membresia.id and k.anulado_en is null
        and k.inicio <= v_sesion.fecha_local and k.inicio + k.dias - 1 >= v_sesion.fecha_local
    ) then
      perform privado.rechazar('congelada', 'La membresía está congelada ese día');
    end if;
    if cardinality(v_membresia.tipos_clase_ids) > 0
       and not v_sesion.tipo_clase_id = any (v_membresia.tipos_clase_ids) then
      perform privado.rechazar('tipo_no_permitido', 'El plan no incluye este tipo de clase');
    end if;
  end if;

  -- Penalización por no-show: no reserva durante ese día.
  if exists (
    select 1 from public.penalizaciones p
    where p.miembro_id = v_atleta.id and p.levantada_en is null
      and p.fecha = privado.hoy(v_sesion.gym_id)
  ) then
    perform privado.rechazar('penalizado', 'Hoy no puedes reservar por una falta sin aviso');
  end if;

  -- Una por día.
  if exists (
    select 1 from public.reservas r
    where r.miembro_id = v_atleta.id and r.fecha_local = v_sesion.fecha_local
      and privado.reserva_ocupa(r.estado)
  ) then
    perform privado.rechazar('ya_reservo_dia', 'Ya tienes una clase ese día');
  end if;

  -- Límite del plan.
  if v_membresia.tipo_limite = 'por_semana' then
    v_lunes := v_sesion.fecha_local - (extract(isodow from v_sesion.fecha_local)::int - 1);
    select count(*) into v_semana from public.reservas r
    where r.miembro_id = v_atleta.id and privado.reserva_ocupa(r.estado)
      and r.fecha_local between v_lunes and v_lunes + 6;
    if v_semana >= v_membresia.clases_por_semana then
      perform privado.rechazar('limite_semanal', 'Ya usaste las clases de tu plan esa semana');
    end if;
  elsif v_membresia.tipo_limite = 'paquete' and v_membresia.clases_restantes < 1 then
    perform privado.rechazar('sin_clases', 'No te quedan clases en el paquete');
  end if;

  -- Cupo, con la sesión bloqueada.
  select count(*) into v_ocupados from public.reservas r
  where r.sesion_id = v_sesion.id and privado.reserva_ocupa(r.estado);
  if v_ocupados >= v_sesion.cupo then
    perform privado.rechazar('llena', 'La clase está llena');
  end if;

  -- Reservar (o volver a reservar una que se había cancelado).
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

  -- F5-06: la lista de espera es opcional. Con una clase reservada ese día, el
  -- atleta sale de las listas de espera de las otras clases de ese día, sin
  -- más efecto (no se descontó nada al unirse).
  update public.reservas
  set estado = 'cancelada', cancelada_en = now(), cancelada_por = v_yo
  where miembro_id = v_atleta.id and fecha_local = v_sesion.fecha_local
    and estado = 'en_espera' and id <> v_id;

  if v_origen <> 'atleta' then
    perform privado.auditar(v_sesion.gym_id, 'reservar_a_nombre', 'reservas', v_id, null,
      jsonb_build_object('sesion_id', v_sesion.id, 'miembro_id', v_atleta.id));
  end if;

  return v_id;
end;
$$;

create function public.unirse_lista_espera(p_sesion_id uuid)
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
  v_semana int;
  v_lunes date;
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

  if v_atleta.estado <> 'activo' then
    perform privado.rechazar('cuenta_no_activa', 'La cuenta no está activa');
  end if;
  if cardinality(privado.faltantes_perfil(v_atleta.id)) > 0 then
    perform privado.rechazar('perfil_incompleto', 'Falta completar el perfil');
  end if;
  if v_sesion.estado <> 'programada' then
    perform privado.rechazar('sesion_cancelada', 'La clase está cancelada');
  end if;
  if now() > v_sesion.inicia_en - make_interval(mins => privado.regla_gym(v_sesion.gym_id, 'corte_reserva_min', 15)) then
    perform privado.rechazar('cerrada', 'Las reservas de esta clase ya cerraron');
  end if;
  if v_sesion.fecha_local > privado.ultimo_dia_reservable(v_sesion.gym_id) then
    perform privado.rechazar('fuera_de_ventana', 'Esa semana todavía no abre');
  end if;

  select * into v_previa from public.reservas r
  where r.sesion_id = v_sesion.id and r.miembro_id = v_atleta.id;
  if found and privado.reserva_ocupa(v_previa.estado) then
    perform privado.rechazar('ya_reservada', 'Ya tienes esta clase reservada');
  end if;
  if found and v_previa.estado = 'en_espera' then
    return v_previa.id; -- ya estaba: un segundo clic no hace nada
  end if;

  -- El plan, si no es staff (el staff entrena sin plan).
  if not v_atleta.roles && array['coach', 'admin'] then
    select * into v_membresia from public.membresias m
    where m.miembro_id = v_atleta.id and m.estado = 'vigente'
      and m.inicio <= v_sesion.fecha_local and m.fin >= v_sesion.fecha_local
    limit 1;
    if not found then
      perform privado.rechazar('sin_plan', 'No hay una membresía vigente para ese día');
    end if;
    if exists (
      select 1 from public.congelamientos k
      where k.membresia_id = v_membresia.id and k.anulado_en is null
        and k.inicio <= v_sesion.fecha_local and k.inicio + k.dias - 1 >= v_sesion.fecha_local
    ) then
      perform privado.rechazar('congelada', 'La membresía está congelada ese día');
    end if;
    if cardinality(v_membresia.tipos_clase_ids) > 0
       and not v_sesion.tipo_clase_id = any (v_membresia.tipos_clase_ids) then
      perform privado.rechazar('tipo_no_permitido', 'El plan no incluye este tipo de clase');
    end if;
  end if;

  if exists (
    select 1 from public.penalizaciones p
    where p.miembro_id = v_atleta.id and p.levantada_en is null
      and p.fecha = privado.hoy(v_sesion.gym_id)
  ) then
    perform privado.rechazar('penalizado', 'Hoy no puedes reservar por una falta sin aviso');
  end if;
  if exists (
    select 1 from public.reservas r
    where r.miembro_id = v_atleta.id and r.fecha_local = v_sesion.fecha_local
      and privado.reserva_ocupa(r.estado)
  ) then
    perform privado.rechazar('ya_reservo_dia', 'Ya tienes una clase ese día');
  end if;

  if v_membresia.tipo_limite = 'por_semana' then
    v_lunes := v_sesion.fecha_local - (extract(isodow from v_sesion.fecha_local)::int - 1);
    select count(*) into v_semana from public.reservas r
    where r.miembro_id = v_atleta.id and privado.reserva_ocupa(r.estado)
      and r.fecha_local between v_lunes and v_lunes + 6;
    if v_semana >= v_membresia.clases_por_semana then
      perform privado.rechazar('limite_semanal', 'Ya usaste las clases de tu plan esa semana');
    end if;
  elsif v_membresia.tipo_limite = 'paquete' and v_membresia.clases_restantes < 1 then
    perform privado.rechazar('sin_clases', 'No te quedan clases en el paquete');
  end if;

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

revoke all on function public.unirse_lista_espera(uuid) from public, anon;
grant execute on function public.unirse_lista_espera(uuid) to authenticated;

-- Cuántos esperan en cada clase y mi lugar (null si no estoy), sin nombres.
create function public.lista_espera_sesiones(p_gym_id uuid, p_desde date, p_hasta date)
returns table (sesion_id uuid, en_espera int, mi_lugar int)
language sql
stable
security definer
set search_path = ''
as $$
  with fila as (
    select r.sesion_id, r.miembro_id,
           row_number() over (partition by r.sesion_id order by r.en_espera_desde, r.id)::int as lugar
    from public.reservas r
    where r.gym_id = p_gym_id and r.estado = 'en_espera'
      and r.fecha_local between p_desde and least(p_hasta, p_desde + 31)
  )
  select f.sesion_id, count(*)::int,
         max(f.lugar) filter (where f.miembro_id = privado.mi_miembro(p_gym_id))
  from fila f
  where privado.mi_miembro(p_gym_id) is not null
  group by f.sesion_id;
$$;

revoke all on function public.lista_espera_sesiones(uuid, date, date) from public, anon;
grant execute on function public.lista_espera_sesiones(uuid, date, date) to authenticated;
