-- F1-01: registro del atleta en un gym.
-- La persona crea su cuenta en /{gym}/registro. La primera vez que entra con
-- su correo ya confirmado, la app llama a esta función, que la agrega al gym
-- como atleta con estado 'pendiente': puede completar su perfil, pero no
-- reservar hasta que el admin le asigne un plan o apruebe su pago (F1-12).
-- En F1-11 se agregará el código de registro del gym como requisito.

create function public.unirme_al_gym(p_slug text, p_nombre text, p_apellidos text)
returns uuid
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_usuario uuid := (select auth.uid());
  v_gym uuid;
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

  select g.id into v_gym from public.gyms g where g.slug = p_slug;
  if v_gym is null then
    raise exception 'El gym no existe' using errcode = 'P0002';
  end if;

  -- Si ya es miembro (en cualquier estado) no se cambia nada: unirse dos veces
  -- no duplica la fila ni reactiva a un miembro inactivo.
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

  if v_miembro is null then
    select m.id into v_miembro
    from public.miembros m
    where m.gym_id = v_gym and m.usuario_id = v_usuario;
  end if;

  return v_miembro;
end;
$$;

revoke all on function public.unirme_al_gym(text, text, text) from public, anon;
grant execute on function public.unirme_al_gym(text, text, text) to authenticated;
