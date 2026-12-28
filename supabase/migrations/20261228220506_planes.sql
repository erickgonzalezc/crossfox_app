-- F2-01: planes configurables. Criterio del plan: el admin crea un plan de cada
-- tipo (ilimitado, por semana, por paquete).
--
-- También crea tipos_clase, que estaba prevista para la fase 3: el plan
-- necesita decir qué tipos de clase permite. Las plantillas y las sesiones
-- siguen en la fase 3.
--
-- Acceso (docs/reglas-de-acceso.md):
--   planes, planes_tipos_clase: el atleta lee los activos; el coach lee todos;
--   el admin lee, crea y edita. Un plan no se borra: se desactiva.
--   tipos_clase: todos los miembros leen; el admin crea y edita.

-- ---------------------------------------------------------------------------
-- tipos_clase
-- ---------------------------------------------------------------------------

create table public.tipos_clase (
  id uuid primary key default gen_random_uuid(),
  gym_id uuid not null references public.gyms (id) on delete restrict,
  nombre text not null check (char_length(trim(nombre)) between 1 and 40),
  color text not null default '#e11d48' check (color ~ '^#[0-9a-fA-F]{6}$'),
  activo boolean not null default true,
  creado_en timestamptz not null default now(),
  actualizado_en timestamptz not null default now(),
  unique (gym_id, id)
);

create unique index tipos_clase_nombre_unico on public.tipos_clase (gym_id, lower(trim(nombre)));

create trigger tipos_clase_actualizado_en
before update on public.tipos_clase
for each row execute function privado.tocar_actualizado_en();

alter table public.tipos_clase enable row level security;

revoke all on public.tipos_clase from anon, authenticated;
grant select on public.tipos_clase to authenticated;
grant insert (id, gym_id, nombre, color, activo) on public.tipos_clase to authenticated;
grant update (nombre, color, activo) on public.tipos_clase to authenticated;

create policy "miembros ven los tipos de clase de su gym"
on public.tipos_clase for select to authenticated
using ((select privado.mi_miembro(gym_id)) is not null);

create policy "admin crea tipos de clase"
on public.tipos_clase for insert to authenticated
with check ((select privado.tengo_rol(gym_id, 'admin')));

create policy "admin edita tipos de clase"
on public.tipos_clase for update to authenticated
using ((select privado.tengo_rol(gym_id, 'admin')))
with check ((select privado.tengo_rol(gym_id, 'admin')));

-- ---------------------------------------------------------------------------
-- planes
-- ---------------------------------------------------------------------------

create table public.planes (
  id uuid primary key default gen_random_uuid(),
  gym_id uuid not null references public.gyms (id) on delete restrict,
  nombre text not null check (char_length(trim(nombre)) between 1 and 60),
  descripcion text not null default '' check (char_length(descripcion) <= 300),
  precio numeric(12, 2) not null check (precio >= 0),
  moneda text not null default 'CRC' check (moneda in ('CRC', 'USD')),
  tipo_limite text not null check (tipo_limite in ('ilimitado', 'por_semana', 'paquete')),
  clases_por_semana int check (clases_por_semana between 1 and 14),
  clases_paquete int check (clases_paquete between 1 and 200),
  vigencia_dias int not null check (vigencia_dias between 1 and 400),
  activo boolean not null default true,
  creado_en timestamptz not null default now(),
  actualizado_en timestamptz not null default now(),
  unique (gym_id, id),
  -- Cada tipo de límite lleva su número, y solo el suyo.
  check (
    case tipo_limite
      when 'ilimitado' then clases_por_semana is null and clases_paquete is null
      when 'por_semana' then clases_por_semana is not null and clases_paquete is null
      when 'paquete' then clases_paquete is not null and clases_por_semana is null
    end
  )
);

-- Dos planes activos del mismo gym no pueden llamarse igual. Uno desactivado
-- sí puede repetir nombre, para recrear un plan viejo.
create unique index planes_nombre_activo_unico
on public.planes (gym_id, lower(trim(nombre)))
where activo;

create trigger planes_actualizado_en
before update on public.planes
for each row execute function privado.tocar_actualizado_en();

-- Cada cambio de un plan queda en la auditoría (docs/modelo-de-datos.md, 7).
create function privado.auditar_plan()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform privado.auditar(
    new.gym_id,
    case tg_op when 'INSERT' then 'crear_plan' else 'editar_plan' end,
    'planes',
    new.id,
    case tg_op when 'INSERT' then null else to_jsonb(old) end,
    to_jsonb(new)
  );
  return new;
end;
$$;

revoke all on function privado.auditar_plan() from public, anon, authenticated;

create trigger planes_auditoria
after insert or update on public.planes
for each row execute function privado.auditar_plan();

alter table public.planes enable row level security;

revoke all on public.planes from anon, authenticated;
grant select on public.planes to authenticated;
grant insert (
  id, gym_id, nombre, descripcion, precio, moneda, tipo_limite,
  clases_por_semana, clases_paquete, vigencia_dias, activo
) on public.planes to authenticated;
grant update (
  nombre, descripcion, precio, moneda, tipo_limite,
  clases_por_semana, clases_paquete, vigencia_dias, activo
) on public.planes to authenticated;

-- El atleta (también el pendiente, que necesita elegir plan para pagar) ve los
-- activos. Coach y admin ven todos.
create policy "miembros ven los planes activos"
on public.planes for select to authenticated
using (activo and (select privado.mi_miembro(gym_id)) is not null);

create policy "staff ve todos los planes"
on public.planes for select to authenticated
using ((select privado.soy_staff(gym_id)));

create policy "admin crea planes"
on public.planes for insert to authenticated
with check ((select privado.tengo_rol(gym_id, 'admin')));

create policy "admin edita planes"
on public.planes for update to authenticated
using ((select privado.tengo_rol(gym_id, 'admin')))
with check ((select privado.tengo_rol(gym_id, 'admin')));

-- ---------------------------------------------------------------------------
-- planes_tipos_clase: qué tipos de clase permite cada plan. Un plan sin filas
-- aquí permite todos los tipos.
-- ---------------------------------------------------------------------------

create table public.planes_tipos_clase (
  gym_id uuid not null,
  plan_id uuid not null,
  tipo_clase_id uuid not null,
  primary key (plan_id, tipo_clase_id),
  foreign key (gym_id, plan_id) references public.planes (gym_id, id) on delete cascade,
  foreign key (gym_id, tipo_clase_id) references public.tipos_clase (gym_id, id) on delete cascade
);

create index planes_tipos_clase_tipo_idx on public.planes_tipos_clase (gym_id, tipo_clase_id);

alter table public.planes_tipos_clase enable row level security;

revoke all on public.planes_tipos_clase from anon, authenticated;
grant select, insert, delete on public.planes_tipos_clase to authenticated;

create policy "miembros ven los tipos de los planes que ven"
on public.planes_tipos_clase for select to authenticated
using (
  exists (select 1 from public.planes p where p.gym_id = planes_tipos_clase.gym_id and p.id = plan_id)
);

create policy "admin agrega tipos a un plan"
on public.planes_tipos_clase for insert to authenticated
with check ((select privado.tengo_rol(gym_id, 'admin')));

create policy "admin quita tipos de un plan"
on public.planes_tipos_clase for delete to authenticated
using ((select privado.tengo_rol(gym_id, 'admin')));
