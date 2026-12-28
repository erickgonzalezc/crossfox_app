-- F1-02: tablas de gyms y miembros (perfiles y roles) con RLS.
-- Diseño: docs/modelo-de-datos.md (sección 1) y docs/reglas-de-acceso.md.

-- ---------------------------------------------------------------------------
-- Utilidades
-- ---------------------------------------------------------------------------

-- Mantiene actualizado_en al día en cada update.
create function privado.tocar_actualizado_en()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.actualizado_en := now();
  return new;
end;
$$;

-- ---------------------------------------------------------------------------
-- gyms
-- ---------------------------------------------------------------------------

create table public.gyms (
  id uuid primary key default gen_random_uuid(),
  nombre text not null check (char_length(nombre) between 2 and 80),
  -- Mismas reglas que src/rutas/slug.ts: si cambia una, cambia la otra.
  slug text not null unique check (
    char_length(slug) between 3 and 40
    and slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'
    and slug <> all (array[
      'admin', 'api', 'app', 'assets', 'auth', 'ayuda', 'cuenta', 'entrar',
      'favicon', 'gym', 'gyms', 'icons', 'legal', 'manifest', 'privacidad',
      'registro', 'salir', 'soporte', 'static', 'terminos'
    ])
  ),
  zona_horaria text not null default 'America/Costa_Rica',
  moneda text not null default 'CRC' check (moneda ~ '^[A-Z]{3}$'),
  -- Identidad visual (docs/diseno.md). La app aclara un acento ilegible.
  acento text not null default '#C6F432' check (acento ~ '^#[0-9A-F]{6}$'),
  logo_path text check (char_length(logo_path) <= 300),
  -- Registro con código del gym (F1-11).
  codigo_registro text unique check (char_length(codigo_registro) between 6 and 40),
  codigo_rotado_en timestamptz,
  -- Reglas configurables: minutos de corte, apertura de la semana, etc.
  configuracion jsonb not null default '{}'::jsonb check (jsonb_typeof(configuracion) = 'object'),
  creado_en timestamptz not null default now(),
  actualizado_en timestamptz not null default now()
);

create trigger gyms_actualizado_en
before update on public.gyms
for each row execute function privado.tocar_actualizado_en();

-- ---------------------------------------------------------------------------
-- miembros: una persona dentro de un gym
-- ---------------------------------------------------------------------------

create table public.miembros (
  id uuid primary key default gen_random_uuid(),
  gym_id uuid not null references public.gyms (id) on delete restrict,
  usuario_id uuid not null references auth.users (id) on delete cascade,
  roles text[] not null default array['atleta'] check (
    cardinality(roles) between 1 and 3
    and roles <@ array['admin', 'coach', 'atleta']
  ),
  estado text not null default 'pendiente' check (estado in ('pendiente', 'activo', 'inactivo')),
  nombre text not null default '' check (char_length(nombre) <= 80),
  apellidos text not null default '' check (char_length(apellidos) <= 80),
  telefono text check (char_length(telefono) <= 30),
  fecha_nacimiento date check (fecha_nacimiento > date '1900-01-01'),
  foto_path text check (char_length(foto_path) <= 300),
  perfil_completo_en timestamptz,
  creado_en timestamptz not null default now(),
  actualizado_en timestamptz not null default now(),
  unique (gym_id, usuario_id),
  -- Destino de las llaves foráneas compuestas (gym_id, miembro_id) de las
  -- demás tablas: garantiza que nunca apunten a un miembro de otro gym.
  unique (gym_id, id)
);

create index miembros_usuario_id_idx on public.miembros (usuario_id);

create trigger miembros_actualizado_en
before update on public.miembros
for each row execute function privado.tocar_actualizado_en();

-- ---------------------------------------------------------------------------
-- Funciones de apoyo para las políticas (docs/reglas-de-acceso.md)
-- ---------------------------------------------------------------------------
-- security definer: leen miembros sin pasar por su RLS (si no, la política de
-- miembros se llamaría a sí misma). Las políticas las envuelven en (select ...)
-- para que Postgres las evalúe una vez por consulta.

-- El id de mi fila de miembros en ese gym, si estoy activo o pendiente.
create function privado.mi_miembro(p_gym_id uuid)
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select m.id
  from public.miembros m
  where m.gym_id = p_gym_id
    and m.usuario_id = (select auth.uid())
    and m.estado in ('pendiente', 'activo');
$$;

-- ¿Tengo ese rol en ese gym y estoy activo?
create function privado.tengo_rol(p_gym_id uuid, p_rol text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.miembros m
    where m.gym_id = p_gym_id
      and m.usuario_id = (select auth.uid())
      and m.estado = 'activo'
      and p_rol = any (m.roles)
  );
$$;

-- ¿Soy coach o admin en ese gym?
create function privado.soy_staff(p_gym_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.miembros m
    where m.gym_id = p_gym_id
      and m.usuario_id = (select auth.uid())
      and m.estado = 'activo'
      and m.roles && array['coach', 'admin']
  );
$$;

-- La fecha de hoy en la zona horaria del gym.
create function privado.hoy(p_gym_id uuid)
returns date
language sql
stable
security definer
set search_path = ''
as $$
  select (now() at time zone g.zona_horaria)::date
  from public.gyms g
  where g.id = p_gym_id;
$$;

-- Las políticas se evalúan con el rol de quien consulta, así que authenticated
-- necesita usar el esquema y ejecutar estas funciones. El esquema sigue fuera
-- de la API: nadie puede llamarlas por HTTP, y lo demás de privado sigue cerrado.
grant usage on schema privado to authenticated;
revoke all on function privado.mi_miembro(uuid) from public, anon;
revoke all on function privado.tengo_rol(uuid, text) from public, anon;
revoke all on function privado.soy_staff(uuid) from public, anon;
revoke all on function privado.hoy(uuid) from public, anon;
revoke all on function privado.tocar_actualizado_en() from public, anon, authenticated;
grant execute on function privado.mi_miembro(uuid) to authenticated;
grant execute on function privado.tengo_rol(uuid, text) to authenticated;
grant execute on function privado.soy_staff(uuid) to authenticated;
grant execute on function privado.hoy(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Permisos y RLS
-- ---------------------------------------------------------------------------
-- Supabase da todos los permisos a anon y authenticated sobre las tablas
-- nuevas de public. Se quitan y se dan solo los de la matriz.

alter table public.gyms enable row level security;
alter table public.miembros enable row level security;

revoke all on public.gyms from anon, authenticated;
revoke all on public.miembros from anon, authenticated;

-- gyms: lo leen sus miembros; el admin edita la identidad y la configuración.
grant select on public.gyms to authenticated;
grant update (nombre, acento, logo_path, configuracion) on public.gyms to authenticated;

create policy "miembros leen su gym"
on public.gyms for select to authenticated
using ((select privado.mi_miembro(id)) is not null);

create policy "admin edita su gym"
on public.gyms for update to authenticated
using ((select privado.tengo_rol(id, 'admin')))
with check ((select privado.tengo_rol(id, 'admin')));

-- miembros: cada quien lee y edita sus datos de perfil; coach y admin leen a
-- todos los de su gym; el admin edita perfiles. Roles, estado y
-- perfil_completo_en no tienen permiso de update: cambian solo por funciones
-- (F1-04, F1-12, F1-14).
grant select on public.miembros to authenticated;
grant update (nombre, apellidos, telefono, fecha_nacimiento, foto_path) on public.miembros to authenticated;

create policy "cada quien lee su fila"
on public.miembros for select to authenticated
using (usuario_id = (select auth.uid()) and estado <> 'inactivo');

create policy "staff lee los miembros de su gym"
on public.miembros for select to authenticated
using ((select privado.soy_staff(gym_id)));

create policy "cada quien edita su perfil"
on public.miembros for update to authenticated
using (usuario_id = (select auth.uid()) and estado <> 'inactivo')
with check (usuario_id = (select auth.uid()));

create policy "admin edita perfiles de su gym"
on public.miembros for update to authenticated
using ((select privado.tengo_rol(gym_id, 'admin')))
with check ((select privado.tengo_rol(gym_id, 'admin')));

-- ---------------------------------------------------------------------------
-- Datos públicos del gym, para la pantalla de entrar y de registro
-- ---------------------------------------------------------------------------
-- Única puerta para anon (docs/reglas-de-acceso.md): solo nombre, slug,
-- acento y logo. Nunca el código de registro ni la configuración.

create function public.gym_publico(p_slug text)
returns table (nombre text, slug text, acento text, logo_path text)
language sql
stable
security definer
set search_path = ''
as $$
  select g.nombre, g.slug, g.acento, g.logo_path
  from public.gyms g
  where g.slug = p_slug;
$$;

revoke all on function public.gym_publico(text) from public;
grant execute on function public.gym_publico(text) to anon, authenticated;
