-- F3-07: con quién entreno. En el calendario, el atleta ve las fotos de los
-- inscritos de cada clase y, al tocarlas, la lista con su nombre (decisión del
-- dueño del gym del 2026-12-29: en todas las clases, no solo en las suyas).
--
-- La tabla miembros no se abre a los atletas: esta función devuelve solo el
-- nombre, la inicial del apellido y la ruta de la foto de quienes ocupan un
-- lugar (reservada, asistió o no-show). Nunca el teléfono, la ficha de salud
-- ni el plan, y tampoco la lista de espera. La foto se ve con una URL firmada:
-- la política de Storage ya deja ver a los miembros las fotos de su gym.

create function public.inscritos_sesiones(p_gym_id uuid, p_desde date, p_hasta date)
returns table (sesion_id uuid, nombre text, inicial text, foto_path text, soy_yo boolean)
language sql
stable
security definer
set search_path = ''
as $$
  select r.sesion_id,
         m.nombre,
         nullif(upper(left(btrim(coalesce(m.apellidos, '')), 1)), ''),
         m.foto_path,
         m.id = privado.mi_miembro(p_gym_id)
  from public.reservas r
  join public.miembros m on m.id = r.miembro_id
  where r.gym_id = p_gym_id
    and privado.mi_miembro(p_gym_id) is not null
    and privado.reserva_ocupa(r.estado)
    and r.fecha_local between p_desde and least(p_hasta, p_desde + 31)
  order by r.sesion_id, r.creado_en;
$$;

revoke all on function public.inscritos_sesiones(uuid, date, date) from public, anon;
grant execute on function public.inscritos_sesiones(uuid, date, date) to authenticated;
