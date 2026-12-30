-- F1-18: contraseña temporal generada por el admin y cambio obligatorio al
-- entrar. La versión de prueba no envía correos (ni de confirmación ni de
-- recuperación): quien olvida su contraseña se la pide al admin del gym.
--
-- 1. public.generar_clave_temporal(miembro) genera una contraseña aleatoria,
--    la pone en la cuenta (auth.users, con bcrypt, como Supabase Auth) y la
--    devuelve una sola vez. No se guarda en ningún otro lado ni se audita.
-- 2. La cuenta queda marcada en app_metadata.clave_temporal_en, que viaja en
--    el token de sesión y el usuario no puede cambiar: la app lo manda a poner
--    su propia contraseña antes de usar cualquier otra pantalla.
-- 3. Un trigger en auth.users quita la marca en cuanto la contraseña cambia
--    por otra vía (el usuario pone la suya con supabase.auth.updateUser).

-- ---------------------------------------------------------------------------
-- La marca se quita sola al cambiar la contraseña
-- ---------------------------------------------------------------------------
-- generar_clave_temporal() cambia la contraseña y pone una marca nueva (con su
-- hora) en el mismo update: ahí la marca cambia y se respeta. Cualquier otro
-- cambio de contraseña deja la marca igual, y entonces se quita.

create function privado.quitar_clave_temporal()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.encrypted_password is distinct from old.encrypted_password
     and new.raw_app_meta_data -> 'clave_temporal_en' is not distinct from old.raw_app_meta_data -> 'clave_temporal_en'
     and new.raw_app_meta_data ? 'clave_temporal_en' then
    new.raw_app_meta_data := new.raw_app_meta_data - 'clave_temporal_en';
  end if;
  return new;
end;
$$;

revoke all on function privado.quitar_clave_temporal() from public, anon, authenticated;

create trigger usuarios_quitar_clave_temporal
before update of encrypted_password on auth.users
for each row execute function privado.quitar_clave_temporal();

-- ---------------------------------------------------------------------------
-- generar_clave_temporal
-- ---------------------------------------------------------------------------
-- Solo el admin del gym, para coaches y atletas de su gym. No para otro admin
-- (ni para sí mismo): para un admin queda el método manual de docs/publicar.md.
-- Tampoco para quien también es miembro de otro gym: el admin de un gym no debe
-- poder entrar a la cuenta que esa persona usa en otro.

create function public.generar_clave_temporal(p_miembro_id uuid)
returns text
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_miembro public.miembros;
  -- Sin letras ni números que se confunden al dictarla (i, l, o, 0, 1).
  v_alfabeto constant text := 'abcdefghjkmnpqrstuvwxyz23456789';
  v_bytes bytea := extensions.gen_random_bytes(10);
  v_clave text;
  v_sesiones integer;
begin
  select * into v_miembro from public.miembros where id = p_miembro_id for update;
  if v_miembro.id is null or not privado.tengo_rol(v_miembro.gym_id, 'admin') then
    perform privado.rechazar('sin_permiso', 'Solo el admin del gym genera contraseñas temporales');
  end if;
  if 'admin' = any (v_miembro.roles) then
    perform privado.rechazar('es_admin', 'No se genera una contraseña temporal para un admin');
  end if;
  if exists (
    select 1 from public.miembros m
    where m.usuario_id = v_miembro.usuario_id and m.gym_id <> v_miembro.gym_id
  ) then
    perform privado.rechazar('otro_gym', 'Esta cuenta también es de otro gym');
  end if;

  -- 10 caracteres de 31: unos 49 bits. El módulo sesga un poco ocho de los
  -- caracteres (9/256 contra 8/256); para una clave que dura hasta que el
  -- usuario pone la suya, alcanza.
  select string_agg(substr(v_alfabeto, get_byte(v_bytes, i) % char_length(v_alfabeto) + 1, 1), '' order by i)
  into v_clave
  from generate_series(0, 9) as i;

  update auth.users
  set encrypted_password = extensions.crypt(v_clave, extensions.gen_salt('bf')),
      raw_app_meta_data = coalesce(raw_app_meta_data, '{}'::jsonb)
        || jsonb_build_object('clave_temporal_en', clock_timestamp()),
      updated_at = now()
  where id = v_miembro.usuario_id;

  -- Se cierran las sesiones abiertas (por ejemplo, en un celular perdido). Los
  -- tokens de refresco caen con su sesión.
  delete from auth.sessions where user_id = v_miembro.usuario_id;
  get diagnostics v_sesiones = row_count;

  perform privado.auditar(v_miembro.gym_id, 'generar_clave_temporal', 'miembros', v_miembro.id,
    null, jsonb_build_object('sesiones_cerradas', v_sesiones));

  return v_clave;
end;
$$;

revoke all on function public.generar_clave_temporal(uuid) from public, anon;
grant execute on function public.generar_clave_temporal(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- miembros_con_correo: además, si tiene una contraseña temporal sin cambiar
-- ---------------------------------------------------------------------------

drop function public.miembros_con_correo(uuid);

create function public.miembros_con_correo(p_gym_id uuid)
returns table (
  id uuid,
  nombre text,
  apellidos text,
  correo text,
  roles text[],
  estado text,
  creado_en timestamptz,
  clave_temporal_en timestamptz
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
    select m.id, m.nombre, m.apellidos, u.email::text, m.roles, m.estado, m.creado_en,
           (u.raw_app_meta_data ->> 'clave_temporal_en')::timestamptz
    from public.miembros m
    join auth.users u on u.id = m.usuario_id
    where m.gym_id = p_gym_id;
end;
$$;

revoke all on function public.miembros_con_correo(uuid) from public, anon;
grant execute on function public.miembros_con_correo(uuid) to authenticated;
