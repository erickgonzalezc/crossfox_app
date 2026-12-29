-- F3-03: modificar o cancelar una sesión puntual (feriados, cambios de coach).
-- Criterio del plan: las reservas afectadas quedan notificadas y liberadas.
--
-- Las reservas llegan en F3-04 y las notificaciones en la fase 6. Por ahora:
--   * El admin cambia la hora, la duración, el tipo, el coach o el cupo de una
--     sesión, la cancela con un motivo, la reactiva, o crea una sesión puntual
--     (sin plantilla, por ejemplo una clase especial).
--   * El coach puede cambiar el coach de una sesión, para cubrir una clase.
--   * Una sesión cambiada a mano queda "modificada": al cambiar la plantilla,
--     sus sesiones modificadas no se tocan, ni se crea otra para esa fecha.
-- F3-04 debe agregar a cancelar_sesion() la cancelación de sus reservas (y la
-- devolución de la clase al paquete), y la fase 6 el aviso a esos atletas.
--
-- Todo pasa por funciones; queda en la auditoría.

alter table public.sesiones
  add column modificada boolean not null default false,
  add column cancelada_en timestamptz,
  add column cancelada_por uuid,
  add foreign key (gym_id, cancelada_por) references public.miembros (gym_id, id) on delete set null (cancelada_por),
  -- Cancelada si y solo si tiene motivo y fecha.
  add constraint sesiones_cancelada_con_motivo check (
    (estado = 'cancelada') = (motivo_cancelacion is not null)
    and (estado = 'cancelada') = (cancelada_en is not null)
  );

-- ---------------------------------------------------------------------------
-- El horario no pisa lo que se cambió a mano.
-- ---------------------------------------------------------------------------

create or replace function privado.generar_sesiones(
  p_gym_id uuid default null,
  p_plantilla_id uuid default null,
  p_despues_de timestamptz default null
)
returns int
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_creadas int;
begin
  with dias as (
    select g.id as gym_id, g.zona_horaria, (privado.hoy(g.id) + n) as fecha
    from public.gyms g
    cross join generate_series(0, 13) as n
    where p_gym_id is null or g.id = p_gym_id
  ),
  nuevas as (
    insert into public.sesiones (
      gym_id, plantilla_id, tipo_clase_id, coach_id, fecha_local, inicia_en, termina_en, cupo
    )
    select p.gym_id, p.id, p.tipo_clase_id, p.coach_id, d.fecha, h.inicia_en, h.termina_en, p.cupo
    from dias d
    join public.plantillas_clase p
      on p.gym_id = d.gym_id
     and p.activa
     and p.dia_semana = extract(isodow from d.fecha)
     and p.vigente_desde <= d.fecha
     and (p.vigente_hasta is null or p.vigente_hasta >= d.fecha)
    cross join lateral (
      select
        (d.fecha + p.hora_inicio) at time zone d.zona_horaria as inicia_en,
        (d.fecha + p.hora_inicio + make_interval(mins => p.duracion_min)) at time zone d.zona_horaria as termina_en
    ) h
    where (p_plantilla_id is null or p.id = p_plantilla_id)
      and (p_despues_de is null or h.inicia_en > p_despues_de)
      -- Esa fecha ya se cambió o se canceló a mano: se respeta.
      and not exists (
        select 1 from public.sesiones s
        where s.plantilla_id = p.id and s.fecha_local = d.fecha and s.modificada
      )
    on conflict (plantilla_id, inicia_en) do nothing
    returning 1
  )
  select count(*) into v_creadas from nuevas;

  return v_creadas;
end;
$$;

create or replace function privado.sincronizar_plantilla()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'UPDATE' then
    delete from public.sesiones s
    where s.plantilla_id = new.id
      and s.inicia_en > now()
      and not s.modificada;
    perform privado.generar_sesiones(new.gym_id, new.id, now());
  else
    perform privado.generar_sesiones(new.gym_id, new.id);
  end if;
  return null;
end;
$$;

-- ---------------------------------------------------------------------------
-- Ayudantes
-- ---------------------------------------------------------------------------

-- El coach tiene que ser coach o admin activo del gym (null: sin coach).
create function privado.revisar_coach(p_gym_id uuid, p_coach_id uuid)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if p_coach_id is not null and not exists (
    select 1 from public.miembros m
    where m.gym_id = p_gym_id and m.id = p_coach_id
      and m.estado = 'activo' and m.roles && array['coach', 'admin']
  ) then
    raise exception 'El coach tiene que ser coach o admin activo del gym' using errcode = '22023';
  end if;
end;
$$;

revoke all on function privado.revisar_coach(uuid, uuid) from public, anon, authenticated;

-- La sesión, bloqueada, si quien llama tiene el rol pedido en su gym.
create function privado.sesion_para_cambiar(p_sesion_id uuid, p_solo_admin boolean)
returns public.sesiones
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_sesion public.sesiones;
begin
  select * into v_sesion from public.sesiones s where s.id = p_sesion_id for update;
  if not found
     or (p_solo_admin and not privado.tengo_rol(v_sesion.gym_id, 'admin'))
     or (not p_solo_admin and not privado.soy_staff(v_sesion.gym_id)) then
    raise exception 'Sin permiso sobre esta sesión' using errcode = '42501';
  end if;
  if v_sesion.inicia_en <= now() then
    raise exception 'La sesión ya empezó' using errcode = '22023';
  end if;
  return v_sesion;
end;
$$;

revoke all on function privado.sesion_para_cambiar(uuid, boolean) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Admin: cambiar una sesión (hora del mismo día, duración, tipo, coach, cupo).
-- ---------------------------------------------------------------------------

create function public.modificar_sesion(
  p_sesion_id uuid,
  p_hora time,
  p_duracion_min int,
  p_tipo_clase_id uuid,
  p_cupo int,
  p_coach_id uuid default null
)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_antes public.sesiones;
  v_despues public.sesiones;
  v_inicio timestamptz;
begin
  v_antes := privado.sesion_para_cambiar(p_sesion_id, true);
  if v_antes.estado <> 'programada' then
    raise exception 'La sesión está cancelada' using errcode = '22023';
  end if;
  if p_duracion_min not between 15 and 240 or p_cupo not between 1 and 100 then
    raise exception 'Duración o cupo fuera de rango' using errcode = '22023';
  end if;
  perform privado.revisar_coach(v_antes.gym_id, p_coach_id);
  if p_tipo_clase_id is distinct from v_antes.tipo_clase_id and not exists (
    select 1 from public.tipos_clase t
    where t.gym_id = v_antes.gym_id and t.id = p_tipo_clase_id and t.activo
  ) then
    raise exception 'El tipo de clase no está disponible' using errcode = '22023';
  end if;

  select (v_antes.fecha_local + p_hora) at time zone g.zona_horaria into v_inicio
  from public.gyms g where g.id = v_antes.gym_id;
  if v_inicio <= now() then
    raise exception 'La nueva hora ya pasó' using errcode = '22023';
  end if;

  update public.sesiones
  set inicia_en = v_inicio,
      termina_en = v_inicio + make_interval(mins => p_duracion_min),
      tipo_clase_id = p_tipo_clase_id,
      coach_id = p_coach_id,
      cupo = p_cupo,
      modificada = true
  where id = p_sesion_id
  returning * into v_despues;

  perform privado.auditar(v_antes.gym_id, 'modificar_sesion', 'sesiones', p_sesion_id,
    to_jsonb(v_antes), to_jsonb(v_despues));
end;
$$;

revoke all on function public.modificar_sesion(uuid, time, int, uuid, int, uuid) from public, anon;
grant execute on function public.modificar_sesion(uuid, time, int, uuid, int, uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Coach o admin: cambiar quién da la clase (cubrir a otro coach).
-- ---------------------------------------------------------------------------

create function public.cambiar_coach_sesion(p_sesion_id uuid, p_coach_id uuid)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_antes public.sesiones;
begin
  v_antes := privado.sesion_para_cambiar(p_sesion_id, false);
  if v_antes.estado <> 'programada' then
    raise exception 'La sesión está cancelada' using errcode = '22023';
  end if;
  perform privado.revisar_coach(v_antes.gym_id, p_coach_id);

  update public.sesiones set coach_id = p_coach_id, modificada = true where id = p_sesion_id;

  perform privado.auditar(v_antes.gym_id, 'cambiar_coach_sesion', 'sesiones', p_sesion_id,
    jsonb_build_object('coach_id', v_antes.coach_id), jsonb_build_object('coach_id', p_coach_id));
end;
$$;

revoke all on function public.cambiar_coach_sesion(uuid, uuid) from public, anon;
grant execute on function public.cambiar_coach_sesion(uuid, uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Admin: cancelar con un motivo que verán los atletas, o reactivar.
-- ---------------------------------------------------------------------------

create function public.cancelar_sesion(p_sesion_id uuid, p_motivo text)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_antes public.sesiones;
  v_motivo text := trim(p_motivo);
begin
  v_antes := privado.sesion_para_cambiar(p_sesion_id, true);
  if v_antes.estado = 'cancelada' then
    return; -- ya estaba: un segundo clic no hace nada
  end if;
  if char_length(coalesce(v_motivo, '')) not between 3 and 300 then
    raise exception 'El motivo debe tener entre 3 y 300 caracteres' using errcode = '22023';
  end if;

  update public.sesiones
  set estado = 'cancelada',
      motivo_cancelacion = v_motivo,
      cancelada_en = now(),
      cancelada_por = privado.mi_miembro(v_antes.gym_id),
      modificada = true
  where id = p_sesion_id;

  -- F3-04: aquí se cancelan sus reservas y se devuelven las clases.
  -- Fase 6: aquí se avisa a esos atletas.

  perform privado.auditar(v_antes.gym_id, 'cancelar_sesion', 'sesiones', p_sesion_id,
    jsonb_build_object('estado', v_antes.estado),
    jsonb_build_object('estado', 'cancelada', 'motivo', v_motivo));
end;
$$;

revoke all on function public.cancelar_sesion(uuid, text) from public, anon;
grant execute on function public.cancelar_sesion(uuid, text) to authenticated;

create function public.reactivar_sesion(p_sesion_id uuid)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_antes public.sesiones;
begin
  v_antes := privado.sesion_para_cambiar(p_sesion_id, true);
  if v_antes.estado <> 'cancelada' then
    return;
  end if;

  update public.sesiones
  set estado = 'programada', motivo_cancelacion = null, cancelada_en = null, cancelada_por = null
  where id = p_sesion_id;

  perform privado.auditar(v_antes.gym_id, 'reactivar_sesion', 'sesiones', p_sesion_id,
    jsonb_build_object('estado', 'cancelada', 'motivo', v_antes.motivo_cancelacion),
    jsonb_build_object('estado', 'programada'));
end;
$$;

revoke all on function public.reactivar_sesion(uuid) from public, anon;
grant execute on function public.reactivar_sesion(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Admin: una sesión puntual, sin plantilla (una clase especial, un horario de
-- feriado). Hasta 90 días adelante.
-- ---------------------------------------------------------------------------

create function public.crear_sesion(
  p_gym_id uuid,
  p_fecha date,
  p_hora time,
  p_duracion_min int,
  p_tipo_clase_id uuid,
  p_cupo int,
  p_coach_id uuid default null
)
returns uuid
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_inicio timestamptz;
  v_id uuid;
  v_sesion public.sesiones;
begin
  if not privado.tengo_rol(p_gym_id, 'admin') then
    raise exception 'Solo el admin del gym' using errcode = '42501';
  end if;
  if p_duracion_min not between 15 and 240 or p_cupo not between 1 and 100 then
    raise exception 'Duración o cupo fuera de rango' using errcode = '22023';
  end if;
  if p_fecha > privado.hoy(p_gym_id) + 90 then
    raise exception 'Hasta 90 días adelante' using errcode = '22023';
  end if;
  perform privado.revisar_coach(p_gym_id, p_coach_id);
  if not exists (
    select 1 from public.tipos_clase t where t.gym_id = p_gym_id and t.id = p_tipo_clase_id and t.activo
  ) then
    raise exception 'El tipo de clase no está disponible' using errcode = '22023';
  end if;

  select (p_fecha + p_hora) at time zone g.zona_horaria into v_inicio from public.gyms g where g.id = p_gym_id;
  if v_inicio <= now() then
    raise exception 'Esa hora ya pasó' using errcode = '22023';
  end if;

  insert into public.sesiones (gym_id, tipo_clase_id, coach_id, fecha_local, inicia_en, termina_en, cupo)
  values (p_gym_id, p_tipo_clase_id, p_coach_id, p_fecha, v_inicio,
          v_inicio + make_interval(mins => p_duracion_min), p_cupo)
  returning * into v_sesion;
  v_id := v_sesion.id;

  perform privado.auditar(p_gym_id, 'crear_sesion', 'sesiones', v_id, null, to_jsonb(v_sesion));
  return v_id;
end;
$$;

revoke all on function public.crear_sesion(uuid, date, time, int, uuid, int, uuid) from public, anon;
grant execute on function public.crear_sesion(uuid, date, time, int, uuid, int, uuid) to authenticated;
