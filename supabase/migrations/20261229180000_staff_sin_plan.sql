-- El staff entrena sin plan (decisión del dueño del gym del 2026-12-29).
--
-- Un coach o un admin reserva la clase en la que quiere entrenar sin membresía
-- vigente, sin límites de plan y sin descontar clases de un paquete. Sigue
-- necesitando la cuenta activa y el perfil completo (descargo, ficha de salud
-- y contacto de emergencia), y respeta el cupo, el corte, la ventana, una clase
-- por día y las penalizaciones. Su reserva queda sin membresía.

alter table public.reservas alter column membresia_id drop not null;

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
        creado_en = now(), cancelada_en = null, cancelada_por = null,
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

  if v_origen <> 'atleta' then
    perform privado.auditar(v_sesion.gym_id, 'reservar_a_nombre', 'reservas', v_id, null,
      jsonb_build_object('sesion_id', v_sesion.id, 'miembro_id', v_atleta.id));
  end if;

  return v_id;
end;
$$;
