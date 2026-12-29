-- F3-01: plantillas semanales de clases. Criterio del plan: el admin crea y
-- edita la plantilla de la semana.
--
-- Una plantilla es una clase que se repite cada semana: día, hora, duración,
-- coach, cupo y tipo de clase. Las sesiones de cada fecha se generan desde
-- aquí en F3-02. Cambiar una plantilla solo afecta las sesiones que se generen
-- después; una sesión ya creada se cambia aparte (F3-03).
--
-- vigente_desde y vigente_hasta permiten cambiar el horario a partir de una
-- fecha: la plantilla vieja termina un día y la nueva empieza el siguiente.
--
-- Acceso (docs/reglas-de-acceso.md): todos los miembros del gym leen; el
-- admin crea y edita. No se borra: se desactiva.

create table public.plantillas_clase (
  id uuid primary key default gen_random_uuid(),
  gym_id uuid not null references public.gyms (id) on delete restrict,
  tipo_clase_id uuid not null,
  -- Sin coach: por ejemplo un Open Gym. Si se va el coach, queda sin asignar.
  coach_id uuid,
  dia_semana smallint not null check (dia_semana between 1 and 7), -- 1 lunes, 7 domingo
  hora_inicio time not null check (extract(second from hora_inicio) = 0),
  duracion_min smallint not null default 60 check (duracion_min between 15 and 240),
  cupo smallint not null check (cupo between 1 and 100),
  vigente_desde date not null default current_date,
  vigente_hasta date,
  activa boolean not null default true,
  creado_en timestamptz not null default now(),
  actualizado_en timestamptz not null default now(),

  unique (gym_id, id),
  foreign key (gym_id, tipo_clase_id) references public.tipos_clase (gym_id, id) on delete restrict,
  foreign key (gym_id, coach_id) references public.miembros (gym_id, id) on delete set null (coach_id),
  check (vigente_hasta is null or vigente_hasta >= vigente_desde),
  -- La misma clase (día, hora y tipo) no se repite en fechas que se cruzan.
  constraint plantillas_sin_repetir exclude using gist (
    gym_id extensions.gist_uuid_ops with operator(pg_catalog.=),
    dia_semana extensions.gist_int2_ops with operator(pg_catalog.=),
    hora_inicio extensions.gist_time_ops with operator(pg_catalog.=),
    tipo_clase_id extensions.gist_uuid_ops with operator(pg_catalog.=),
    daterange(vigente_desde, vigente_hasta, '[]') with operator(pg_catalog.&&)
  ) where (activa)
);

create index plantillas_clase_gym_dia_idx on public.plantillas_clase (gym_id, dia_semana, hora_inicio);
create index plantillas_clase_coach_idx on public.plantillas_clase (gym_id, coach_id);

create trigger plantillas_clase_actualizado_en
before update on public.plantillas_clase
for each row execute function privado.tocar_actualizado_en();

-- El coach tiene que ser coach o admin activo del gym, y el tipo de clase
-- tiene que estar activo. Se revisa solo cuando cambian, para que desactivar
-- un tipo no impida editar el cupo de una plantilla vieja. Lo que no es del
-- gym lo rechaza la llave foránea (23503), después de este trigger.
create function privado.validar_plantilla()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.coach_id is not null
     and (tg_op = 'INSERT' or new.coach_id is distinct from old.coach_id)
     and exists (
       select 1 from public.miembros m
       where m.gym_id = new.gym_id and m.id = new.coach_id
         and not (m.estado = 'activo' and m.roles && array['coach', 'admin'])
     ) then
    raise exception 'El coach tiene que ser coach o admin activo del gym' using errcode = '22023';
  end if;

  if (tg_op = 'INSERT' or new.tipo_clase_id is distinct from old.tipo_clase_id)
     and exists (
       select 1 from public.tipos_clase t
       where t.gym_id = new.gym_id and t.id = new.tipo_clase_id and not t.activo
     ) then
    raise exception 'El tipo de clase está desactivado' using errcode = '22023';
  end if;

  return new;
end;
$$;

revoke all on function privado.validar_plantilla() from public, anon, authenticated;

create trigger plantillas_clase_validar
before insert or update on public.plantillas_clase
for each row execute function privado.validar_plantilla();

create function privado.auditar_plantilla()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform privado.auditar(
    new.gym_id,
    case tg_op when 'INSERT' then 'crear_plantilla' else 'editar_plantilla' end,
    'plantillas_clase',
    new.id,
    case tg_op when 'INSERT' then null else to_jsonb(old) end,
    to_jsonb(new)
  );
  return new;
end;
$$;

revoke all on function privado.auditar_plantilla() from public, anon, authenticated;

create trigger plantillas_clase_auditoria
after insert or update on public.plantillas_clase
for each row execute function privado.auditar_plantilla();

alter table public.plantillas_clase enable row level security;

revoke all on public.plantillas_clase from anon, authenticated;
grant select on public.plantillas_clase to authenticated;
grant insert (
  id, gym_id, tipo_clase_id, coach_id, dia_semana, hora_inicio, duracion_min, cupo,
  vigente_desde, vigente_hasta, activa
) on public.plantillas_clase to authenticated;
grant update (
  tipo_clase_id, coach_id, dia_semana, hora_inicio, duracion_min, cupo,
  vigente_desde, vigente_hasta, activa
) on public.plantillas_clase to authenticated;

-- El horario lo ven todos los miembros, también el pendiente.
create policy "miembros ven el horario de su gym"
on public.plantillas_clase for select to authenticated
using ((select privado.mi_miembro(gym_id)) is not null);

create policy "admin crea plantillas"
on public.plantillas_clase for insert to authenticated
with check ((select privado.tengo_rol(gym_id, 'admin')));

create policy "admin edita plantillas"
on public.plantillas_clase for update to authenticated
using ((select privado.tengo_rol(gym_id, 'admin')))
with check ((select privado.tengo_rol(gym_id, 'admin')));
