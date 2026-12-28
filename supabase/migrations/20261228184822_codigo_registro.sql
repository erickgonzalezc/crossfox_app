-- F1-11: registro con el enlace o el código del gym, y rotación del código.
-- Sin el código vigente nadie se une a un gym. Crear una cuenta de Supabase
-- Auth sin gym no da acceso a nada: RLS no le muestra ningún dato.

-- ---------------------------------------------------------------------------
-- El código solo lo ve el admin, con mi_codigo_registro(). Por eso el permiso
-- de lectura de gyms pasa a ser por columna, sin codigo_registro.
-- ---------------------------------------------------------------------------

revoke select on public.gyms from authenticated;
grant select (
  id, nombre, slug, zona_horaria, moneda, acento, logo_path,
  codigo_rotado_en, configuracion, creado_en, actualizado_en
) on public.gyms to authenticated;

-- Código nuevo: 10 caracteres sin los que se confunden al dictarlos (0/O, 1/I/L).
create function privado.generar_codigo()
returns text
language sql
volatile
set search_path = ''
as $$
  select string_agg(substr('ABCDEFGHJKMNPQRSTUVWXYZ23456789', 1 + (get_byte(b, i) % 31), 1), '' order by i)
  from extensions.gen_random_bytes(10) as b, generate_series(0, 9) as i;
$$;

revoke all on function privado.generar_codigo() from public, anon, authenticated;

-- Normaliza lo que escribe la persona: sin espacios y en mayúsculas.
create function privado.normalizar_codigo(p_codigo text)
returns text
language sql
immutable
set search_path = ''
as $$
  select upper(regexp_replace(coalesce(p_codigo, ''), '\s', '', 'g'));
$$;

revoke all on function privado.normalizar_codigo(text) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- ¿Es válido este código para este gym? Lo usa /registro antes de mostrar el
-- formulario. Solo responde sí o no; nunca devuelve el código.
-- ---------------------------------------------------------------------------

create function public.codigo_registro_valido(p_slug text, p_codigo text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.gyms g
    where g.slug = p_slug
      and g.codigo_registro is not null
      and g.codigo_registro = privado.normalizar_codigo(p_codigo)
  );
$$;

revoke all on function public.codigo_registro_valido(text, text) from public;
grant execute on function public.codigo_registro_valido(text, text) to anon, authenticated;

-- ---------------------------------------------------------------------------
-- El admin lee y cambia el código. Al cambiarlo, el enlace anterior deja de
-- servir para cuentas nuevas; quienes ya son miembros no se ven afectados.
-- ---------------------------------------------------------------------------

create function public.mi_codigo_registro(p_gym_id uuid)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not privado.tengo_rol(p_gym_id, 'admin') then
    raise exception 'Solo el admin del gym' using errcode = '42501';
  end if;
  return (select g.codigo_registro from public.gyms g where g.id = p_gym_id);
end;
$$;

create function public.rotar_codigo_registro(p_gym_id uuid)
returns text
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_codigo text;
begin
  if not privado.tengo_rol(p_gym_id, 'admin') then
    raise exception 'Solo el admin del gym' using errcode = '42501';
  end if;

  loop
    v_codigo := privado.generar_codigo();
    begin
      update public.gyms
      set codigo_registro = v_codigo, codigo_rotado_en = now()
      where id = p_gym_id;
      return v_codigo;
    exception when unique_violation then
      -- Otro gym ya tiene ese código (casi imposible): se genera otro.
    end;
  end loop;
end;
$$;

revoke all on function public.mi_codigo_registro(uuid) from public, anon;
revoke all on function public.rotar_codigo_registro(uuid) from public, anon;
grant execute on function public.mi_codigo_registro(uuid) to authenticated;
grant execute on function public.rotar_codigo_registro(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- unirme_al_gym ahora exige el código vigente. Quien ya es miembro no lo
-- necesita: unirse de nuevo solo devuelve su fila, sin cambiar nada.
-- ---------------------------------------------------------------------------

drop function public.unirme_al_gym(text, text, text);

create function public.unirme_al_gym(p_slug text, p_codigo text, p_nombre text, p_apellidos text)
returns uuid
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_usuario uuid := (select auth.uid());
  v_gym uuid;
  v_codigo text;
  v_miembro uuid;
begin
  if v_usuario is null then
    raise exception 'Se necesita una sesión' using errcode = '42501';
  end if;

  if not exists (
    select 1 from auth.users u
    where u.id = v_usuario and u.email_confirmed_at is not null
  ) then
    raise exception 'El correo no está confirmado' using errcode = '42501';
  end if;

  select g.id, g.codigo_registro into v_gym, v_codigo from public.gyms g where g.slug = p_slug;
  if v_gym is null then
    raise exception 'El gym no existe' using errcode = 'P0002';
  end if;

  select m.id into v_miembro
  from public.miembros m
  where m.gym_id = v_gym and m.usuario_id = v_usuario;
  if v_miembro is not null then
    return v_miembro; -- ya es miembro, en cualquier estado: no se cambia nada
  end if;

  if v_codigo is null or v_codigo <> privado.normalizar_codigo(p_codigo) then
    raise exception 'El código de registro no es válido' using errcode = '22023';
  end if;

  insert into public.miembros (gym_id, usuario_id, roles, estado, nombre, apellidos)
  values (
    v_gym,
    v_usuario,
    array['atleta'],
    'pendiente',
    left(trim(coalesce(p_nombre, '')), 80),
    left(trim(coalesce(p_apellidos, '')), 80)
  )
  on conflict (gym_id, usuario_id) do nothing
  returning id into v_miembro;

  if v_miembro is null then -- otra llamada al mismo tiempo ya lo unió
    select m.id into v_miembro
    from public.miembros m
    where m.gym_id = v_gym and m.usuario_id = v_usuario;
  end if;

  return v_miembro;
end;
$$;

revoke all on function public.unirme_al_gym(text, text, text, text) from public, anon;
grant execute on function public.unirme_al_gym(text, text, text, text) to authenticated;
