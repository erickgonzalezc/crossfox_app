-- F3-02: las sesiones (la clase de una fecha) se generan solas a partir de las
-- plantillas. Criterio del plan: cada semana se crean las sesiones sin
-- intervención.
--
-- Una tarea de pg_cron corre todos los días y deja creadas las sesiones de los
-- próximos 14 días. unique (plantilla_id, inicia_en) hace que correr varias
-- veces no duplique nada.
--
-- Cuando el admin crea o cambia una plantilla, sus sesiones futuras se
-- rehacen en el momento, así el cambio se ve sin esperar a la tarea. Todavía
-- no hay reservas: cuando lleguen (F3-04), una sesión con reservas no se borra
-- al cambiar la plantilla; se cambia o se cancela con aviso (F3-03).
--
-- Acceso (docs/reglas-de-acceso.md): todos los miembros del gym leen; nadie
-- las escribe directo. Las cambian funciones (F3-03).

create extension if not exists pg_cron with schema pg_catalog;

create table public.sesiones (
  id uuid primary key default gen_random_uuid(),
  gym_id uuid not null references public.gyms (id) on delete restrict,
  -- null: una sesión puntual, sin plantilla (F3-03).
  plantilla_id uuid,
  tipo_clase_id uuid not null,
  coach_id uuid,
  fecha_local date not null, -- el día de la sesión en la hora del gym
  inicia_en timestamptz not null,
  termina_en timestamptz not null,
  cupo smallint not null check (cupo between 1 and 100),
  estado text not null default 'programada' check (estado in ('programada', 'cancelada')),
  motivo_cancelacion text check (char_length(motivo_cancelacion) <= 300),
  creado_en timestamptz not null default now(),

  unique (gym_id, id),
  unique (plantilla_id, inicia_en),
  foreign key (gym_id, plantilla_id) references public.plantillas_clase (gym_id, id) on delete set null (plantilla_id),
  foreign key (gym_id, tipo_clase_id) references public.tipos_clase (gym_id, id) on delete restrict,
  foreign key (gym_id, coach_id) references public.miembros (gym_id, id) on delete set null (coach_id),
  check (termina_en > inicia_en)
);

create index sesiones_gym_inicio_idx on public.sesiones (gym_id, inicia_en);
create index sesiones_coach_idx on public.sesiones (gym_id, coach_id, inicia_en);

alter table public.sesiones enable row level security;

revoke all on public.sesiones from anon, authenticated;
grant select on public.sesiones to authenticated;

create policy "miembros ven las sesiones de su gym"
on public.sesiones for select to authenticated
using ((select privado.mi_miembro(gym_id)) is not null);

-- ---------------------------------------------------------------------------
-- Generar: crea las sesiones que falten desde hoy hasta 13 días adelante, para
-- un gym o para todos (o una plantilla). Con p_despues_de, solo las que
-- empiezan después de ese momento. Devuelve cuántas creó.
-- ---------------------------------------------------------------------------

create function privado.generar_sesiones(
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
    on conflict (plantilla_id, inicia_en) do nothing
    returning 1
  )
  select count(*) into v_creadas from nuevas;

  return v_creadas;
end;
$$;

revoke all on function privado.generar_sesiones(uuid, uuid, timestamptz) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Al crear o cambiar una plantilla, sus sesiones futuras se rehacen. Las que ya
-- empezaron o pasaron no se tocan: son el historial. Al cambiarla tampoco se
-- crea una sesión en una hora de hoy que ya pasó.
-- ---------------------------------------------------------------------------

create function privado.sincronizar_plantilla()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'UPDATE' then
    delete from public.sesiones s
    where s.plantilla_id = new.id
      and s.inicia_en > now();
    perform privado.generar_sesiones(new.gym_id, new.id, now());
  else
    perform privado.generar_sesiones(new.gym_id, new.id);
  end if;

  return null;
end;
$$;

revoke all on function privado.sincronizar_plantilla() from public, anon, authenticated;

create trigger plantillas_clase_sesiones
after insert or update on public.plantillas_clase
for each row execute function privado.sincronizar_plantilla();

-- Las plantillas que ya existen.
select privado.generar_sesiones();

-- Todos los días a las 00:05 de Costa Rica (06:05 UTC). Un gym en otra zona
-- igual queda cubierto: siempre hay 14 días adelante.
select cron.schedule('generar-sesiones', '5 6 * * *', 'select privado.generar_sesiones()');
