-- F3-11: calendario de feriados del gym que cancela sesiones en bloque.
-- Criterio del plan: el admin bloquea un día completo en un paso.
--
-- Registrar un feriado cancela todas las sesiones de ese día que no han
-- empezado (también las especiales), con el nombre del feriado como motivo.
-- La generación diaria se salta las fechas de feriados. Quitar el feriado
-- reactiva las sesiones que él canceló. Si ese día se quiere dar una clase,
-- se crea una sesión especial (F3-03).
--
-- Acceso (docs/reglas-de-acceso.md): todos los miembros leen los feriados; el
-- admin los registra y los quita con funciones.

create table public.feriados (
  id uuid primary key default gen_random_uuid(),
  gym_id uuid not null references public.gyms (id) on delete restrict,
  fecha date not null,
  nombre text not null check (char_length(trim(nombre)) between 2 and 60),
  creado_por uuid,
  creado_en timestamptz not null default now(),
  unique (gym_id, id),
  unique (gym_id, fecha),
  foreign key (gym_id, creado_por) references public.miembros (gym_id, id) on delete set null (creado_por)
);

alter table public.feriados enable row level security;

revoke all on public.feriados from anon, authenticated;
grant select on public.feriados to authenticated;

create policy "miembros ven los feriados de su gym"
on public.feriados for select to authenticated
using ((select privado.mi_miembro(gym_id)) is not null);

-- Qué feriado canceló la sesión, para devolverla si se quita el feriado.
alter table public.sesiones
  add column feriado_id uuid,
  add foreign key (gym_id, feriado_id) references public.feriados (gym_id, id) on delete set null (feriado_id);

-- ---------------------------------------------------------------------------
-- Cancelar, en un solo lugar: lo usan cancelar_sesion() y los feriados.
-- F3-04: aquí se cancelan las reservas y se devuelven las clases.
-- Fase 6: aquí se avisa a esos atletas.
-- ---------------------------------------------------------------------------

create function privado.cancelar_sesion(p_sesion_id uuid, p_motivo text, p_feriado_id uuid default null)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
begin
  update public.sesiones
  set estado = 'cancelada',
      motivo_cancelacion = p_motivo,
      cancelada_en = now(),
      cancelada_por = privado.mi_miembro(gym_id),
      modificada = true,
      feriado_id = p_feriado_id
  where id = p_sesion_id
    and estado = 'programada';
end;
$$;

revoke all on function privado.cancelar_sesion(uuid, text, uuid) from public, anon, authenticated;

create or replace function public.cancelar_sesion(p_sesion_id uuid, p_motivo text)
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

  perform privado.cancelar_sesion(p_sesion_id, v_motivo);

  perform privado.auditar(v_antes.gym_id, 'cancelar_sesion', 'sesiones', p_sesion_id,
    jsonb_build_object('estado', v_antes.estado),
    jsonb_build_object('estado', 'cancelada', 'motivo', v_motivo));
end;
$$;

-- Reactivar a mano una sesión de un feriado la separa del feriado.
create or replace function public.reactivar_sesion(p_sesion_id uuid)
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
  set estado = 'programada', motivo_cancelacion = null, cancelada_en = null, cancelada_por = null,
      feriado_id = null
  where id = p_sesion_id;

  perform privado.auditar(v_antes.gym_id, 'reactivar_sesion', 'sesiones', p_sesion_id,
    jsonb_build_object('estado', 'cancelada', 'motivo', v_antes.motivo_cancelacion),
    jsonb_build_object('estado', 'programada'));
end;
$$;

-- ---------------------------------------------------------------------------
-- La generación se salta los feriados.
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
      -- Feriado: ese día no hay clases del horario.
      and not exists (
        select 1 from public.feriados f where f.gym_id = d.gym_id and f.fecha = d.fecha
      )
    on conflict (plantilla_id, inicia_en) do nothing
    returning 1
  )
  select count(*) into v_creadas from nuevas;

  return v_creadas;
end;
$$;

-- ---------------------------------------------------------------------------
-- Registrar y quitar feriados (admin). Devuelven cuántas sesiones cambiaron.
-- ---------------------------------------------------------------------------

create function public.registrar_feriado(p_gym_id uuid, p_fecha date, p_nombre text)
returns int
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_nombre text := trim(p_nombre);
  v_feriado public.feriados;
  v_sesion uuid;
  v_canceladas int := 0;
begin
  if not privado.tengo_rol(p_gym_id, 'admin') then
    raise exception 'Solo el admin del gym' using errcode = '42501';
  end if;
  if p_fecha < privado.hoy(p_gym_id) or p_fecha > privado.hoy(p_gym_id) + 366 then
    raise exception 'La fecha va de hoy a un año adelante' using errcode = '22023';
  end if;

  insert into public.feriados (gym_id, fecha, nombre, creado_por)
  values (p_gym_id, p_fecha, v_nombre, privado.mi_miembro(p_gym_id))
  returning * into v_feriado;

  for v_sesion in
    select s.id from public.sesiones s
    where s.gym_id = p_gym_id and s.fecha_local = p_fecha
      and s.estado = 'programada' and s.inicia_en > now()
    for update
  loop
    perform privado.cancelar_sesion(v_sesion, v_nombre, v_feriado.id);
    v_canceladas := v_canceladas + 1;
  end loop;

  perform privado.auditar(p_gym_id, 'registrar_feriado', 'feriados', v_feriado.id, null,
    to_jsonb(v_feriado) || jsonb_build_object('sesiones_canceladas', v_canceladas));
  return v_canceladas;
end;
$$;

revoke all on function public.registrar_feriado(uuid, date, text) from public, anon;
grant execute on function public.registrar_feriado(uuid, date, text) to authenticated;

create function public.quitar_feriado(p_feriado_id uuid)
returns int
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_feriado public.feriados;
  v_reactivadas int;
begin
  select * into v_feriado from public.feriados f where f.id = p_feriado_id for update;
  if not found or not privado.tengo_rol(v_feriado.gym_id, 'admin') then
    raise exception 'Solo el admin del gym' using errcode = '42501';
  end if;
  if v_feriado.fecha < privado.hoy(v_feriado.gym_id) then
    raise exception 'El feriado ya pasó' using errcode = '22023';
  end if;

  -- Vuelven las que canceló el feriado y no han empezado.
  with vueltas as (
    update public.sesiones
    set estado = 'programada', motivo_cancelacion = null, cancelada_en = null, cancelada_por = null,
        feriado_id = null
    where feriado_id = p_feriado_id and inicia_en > now()
    returning 1
  )
  select count(*) into v_reactivadas from vueltas;

  delete from public.feriados where id = p_feriado_id;

  -- Y las del horario que no se crearon por el feriado.
  perform privado.generar_sesiones(v_feriado.gym_id, null, now());

  perform privado.auditar(v_feriado.gym_id, 'quitar_feriado', 'feriados', p_feriado_id,
    to_jsonb(v_feriado), jsonb_build_object('sesiones_reactivadas', v_reactivadas));
  return v_reactivadas;
end;
$$;

revoke all on function public.quitar_feriado(uuid) from public, anon;
grant execute on function public.quitar_feriado(uuid) to authenticated;
