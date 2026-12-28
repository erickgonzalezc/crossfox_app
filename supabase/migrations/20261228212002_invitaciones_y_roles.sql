-- F1-04: el admin invita o crea coaches y asigna roles.
-- Criterio del plan: un coach puede iniciar sesión con permisos de coach.
--
-- Dos caminos:
-- 1. Invitar: el admin crea un enlace para un correo y unos roles. Sirve una
--    sola vez, vence en 7 días y solo lo acepta la cuenta con ese correo. El
--    token se guarda como hash: la base nunca tiene el enlace en texto plano.
-- 2. Asignar roles a alguien que ya es miembro (un atleta que pasa a coach).
-- Siempre queda al menos un admin activo en el gym.

create table public.invitaciones (
  id uuid primary key default gen_random_uuid(),
  gym_id uuid not null references public.gyms (id) on delete cascade,
  correo text not null check (correo = lower(trim(correo)) and correo ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$'),
  roles text[] not null check (
    cardinality(roles) between 1 and 3
    and roles <@ array['admin', 'coach', 'atleta']
  ),
  token_hash text not null unique,
  expira_en timestamptz not null default now() + interval '7 days',
  aceptada_en timestamptz,
  aceptada_por uuid,
  anulada_en timestamptz,
  creada_por uuid,
  creada_en timestamptz not null default now(),
  foreign key (gym_id, creada_por) references public.miembros (gym_id, id) on delete set null (creada_por),
  foreign key (gym_id, aceptada_por) references public.miembros (gym_id, id) on delete set null (aceptada_por)
);

create index invitaciones_gym_idx on public.invitaciones (gym_id, creada_en desc);

alter table public.invitaciones enable row level security;
revoke all on public.invitaciones from anon, authenticated;
-- El admin lee las invitaciones de su gym, sin el hash del token.
grant select (id, gym_id, correo, roles, expira_en, aceptada_en, aceptada_por, anulada_en, creada_por, creada_en)
  on public.invitaciones to authenticated;

create policy "admin lee las invitaciones de su gym"
on public.invitaciones for select to authenticated
using ((select privado.tengo_rol(gym_id, 'admin')));

create function privado.hash_token(p_token text)
returns text
language sql
immutable
set search_path = ''
as $$
  select encode(extensions.digest(coalesce(p_token, ''), 'sha256'), 'hex');
$$;

revoke all on function privado.hash_token(text) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Crear, anular y aceptar invitaciones
-- ---------------------------------------------------------------------------

-- Devuelve el token una sola vez: la app arma el enlace y la base solo guarda el hash.
create function public.crear_invitacion(p_gym_id uuid, p_correo text, p_roles text[])
returns text
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_token text := encode(extensions.gen_random_bytes(24), 'hex');
  v_id uuid;
begin
  if not privado.tengo_rol(p_gym_id, 'admin') then
    raise exception 'Solo el admin del gym' using errcode = '42501';
  end if;

  insert into public.invitaciones (gym_id, correo, roles, token_hash, creada_por)
  values (p_gym_id, lower(trim(p_correo)), p_roles, privado.hash_token(v_token), privado.mi_miembro(p_gym_id))
  returning id into v_id;

  perform privado.auditar(p_gym_id, 'crear_invitacion', 'invitaciones', v_id, null,
    jsonb_build_object('correo', lower(trim(p_correo)), 'roles', p_roles));
  return v_token;
end;
$$;

create function public.anular_invitacion(p_invitacion_id uuid)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_gym uuid;
begin
  select i.gym_id into v_gym from public.invitaciones i where i.id = p_invitacion_id;
  if v_gym is null or not privado.tengo_rol(v_gym, 'admin') then
    raise exception 'Solo el admin del gym' using errcode = '42501';
  end if;

  update public.invitaciones
  set anulada_en = now()
  where id = p_invitacion_id and aceptada_en is null and anulada_en is null;

  if found then
    perform privado.auditar(v_gym, 'anular_invitacion', 'invitaciones', p_invitacion_id, null, null);
  end if;
end;
$$;

-- Para la pantalla de la invitación, antes de entrar: a qué gym, para qué
-- correo y con qué roles. Solo responde con el token vigente.
create function public.invitacion_publica(p_slug text, p_token text)
returns table (correo text, roles text[], expira_en timestamptz)
language sql
stable
security definer
set search_path = ''
as $$
  select i.correo, i.roles, i.expira_en
  from public.invitaciones i
  join public.gyms g on g.id = i.gym_id
  where g.slug = p_slug
    and i.token_hash = privado.hash_token(p_token)
    and i.aceptada_en is null
    and i.anulada_en is null
    and i.expira_en > now();
$$;

create function public.aceptar_invitacion(p_slug text, p_token text)
returns uuid
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_usuario uuid := (select auth.uid());
  v_correo text;
  v_inv public.invitaciones;
  v_miembro uuid;
  v_datos jsonb;
begin
  if v_usuario is null then
    raise exception 'Se necesita una sesión' using errcode = '42501';
  end if;

  select lower(u.email), u.raw_user_meta_data into v_correo, v_datos
  from auth.users u
  where u.id = v_usuario and u.email_confirmed_at is not null;
  if v_correo is null then
    raise exception 'El correo no está confirmado' using errcode = '42501';
  end if;

  select i.* into v_inv
  from public.invitaciones i
  join public.gyms g on g.id = i.gym_id
  where g.slug = p_slug
    and i.token_hash = privado.hash_token(p_token)
    and i.aceptada_en is null
    and i.anulada_en is null
    and i.expira_en > now()
  for update of i;
  if v_inv.id is null then
    raise exception 'La invitación no es válida' using errcode = '22023';
  end if;
  -- Solo la cuenta con el correo invitado: reenviar el enlace no sirve.
  if v_inv.correo <> v_correo then
    raise exception 'La invitación es para otro correo' using errcode = '42501';
  end if;

  select m.id into v_miembro from public.miembros m
  where m.gym_id = v_inv.gym_id and m.usuario_id = v_usuario;

  if v_miembro is null then
    insert into public.miembros (gym_id, usuario_id, roles, estado, nombre, apellidos)
    values (
      v_inv.gym_id, v_usuario, array(select distinct r from unnest(v_inv.roles) r order by r), 'activo',
      left(trim(coalesce(v_datos ->> 'nombre', '')), 80),
      left(trim(coalesce(v_datos ->> 'apellidos', '')), 80)
    )
    returning id into v_miembro;
  else
    -- Ya era miembro: suma los roles invitados y lo activa (el admin lo invitó).
    update public.miembros
    set roles = array(select distinct r from unnest(roles || v_inv.roles) r order by r),
        estado = 'activo'
    where id = v_miembro;
  end if;

  update public.invitaciones
  set aceptada_en = now(), aceptada_por = v_miembro
  where id = v_inv.id;

  perform privado.auditar(v_inv.gym_id, 'aceptar_invitacion', 'invitaciones', v_inv.id, null,
    jsonb_build_object('roles', v_inv.roles));
  return v_miembro;
end;
$$;

revoke all on function public.crear_invitacion(uuid, text, text[]) from public, anon;
revoke all on function public.anular_invitacion(uuid) from public, anon;
revoke all on function public.invitacion_publica(text, text) from public;
revoke all on function public.aceptar_invitacion(text, text) from public, anon;
grant execute on function public.crear_invitacion(uuid, text, text[]) to authenticated;
grant execute on function public.anular_invitacion(uuid) to authenticated;
grant execute on function public.invitacion_publica(text, text) to anon, authenticated;
grant execute on function public.aceptar_invitacion(text, text) to authenticated;

-- ---------------------------------------------------------------------------
-- Asignar roles y estado a un miembro
-- ---------------------------------------------------------------------------

create function public.asignar_roles(p_miembro_id uuid, p_roles text[], p_estado text default null)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_antes public.miembros;
  v_estado text;
begin
  select * into v_antes from public.miembros m where m.id = p_miembro_id for update;
  if v_antes.id is null or not privado.tengo_rol(v_antes.gym_id, 'admin') then
    raise exception 'Solo el admin del gym' using errcode = '42501';
  end if;

  v_estado := coalesce(p_estado, v_antes.estado);
  update public.miembros
  set roles = array(select distinct r from unnest(p_roles) r order by r), estado = v_estado
  where id = p_miembro_id;

  -- El gym nunca se queda sin admin: ni quitándoselo a otro ni a sí mismo.
  if not exists (
    select 1 from public.miembros m
    where m.gym_id = v_antes.gym_id and m.estado = 'activo' and 'admin' = any (m.roles)
  ) then
    raise exception 'El gym necesita al menos un admin activo' using errcode = '23514';
  end if;

  perform privado.auditar(v_antes.gym_id, 'asignar_roles', 'miembros', p_miembro_id,
    jsonb_build_object('roles', v_antes.roles, 'estado', v_antes.estado),
    jsonb_build_object('roles', p_roles, 'estado', v_estado));
end;
$$;

revoke all on function public.asignar_roles(uuid, text[], text) from public, anon;
grant execute on function public.asignar_roles(uuid, text[], text) to authenticated;

-- ---------------------------------------------------------------------------
-- Lista de miembros con su correo, para la pantalla Equipo. El correo vive en
-- auth.users, que la app no lee: solo el admin lo ve, con esta función.
-- ---------------------------------------------------------------------------

create function public.miembros_con_correo(p_gym_id uuid)
returns table (
  id uuid,
  nombre text,
  apellidos text,
  correo text,
  roles text[],
  estado text,
  creado_en timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not privado.tengo_rol(p_gym_id, 'admin') then
    raise exception 'Solo el admin del gym' using errcode = '42501';
  end if;

  return query
    select m.id, m.nombre, m.apellidos, u.email::text, m.roles, m.estado, m.creado_en
    from public.miembros m
    join auth.users u on u.id = m.usuario_id
    where m.gym_id = p_gym_id;
end;
$$;

revoke all on function public.miembros_con_correo(uuid) from public, anon;
grant execute on function public.miembros_con_correo(uuid) to authenticated;
