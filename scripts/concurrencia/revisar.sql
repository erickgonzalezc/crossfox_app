-- Lo que debe quedar después de las cancelaciones a la vez.
\set ON_ERROR_STOP on
create temp table esperado (nombre text, sesion text, estado text);
insert into esperado values
  -- Escenario 1: cada lugar libre fue a una persona distinta.
  ('Ana', '1', 'cancelada'), ('Beto', '1', 'cancelada'), ('Caro', '1', 'reservada'), ('Dani', '1', 'reservada'),
  -- Escenario 2: Gabi queda en una sola clase y Hugo toma el otro lugar.
  ('Eli', '2', 'cancelada'), ('Fito', '3', 'cancelada'), ('Gabi', '2', 'reservada'), ('Gabi', '3', 'cancelada'),
  ('Hugo', '3', 'reservada');

do $$
declare
  v_mal text;
begin
  select string_agg(format('%s en s%s: %s (se esperaba %s)', e.nombre, e.sesion, coalesce(r.estado, 'sin reserva'), e.estado), '; ')
  into v_mal
  from esperado e
  join public.miembros m on m.nombre = e.nombre and m.gym_id = '00000000-0000-0000-0000-0000000000c0'
  left join public.reservas r on r.miembro_id = m.id and r.sesion_id = ('00000000-0000-0000-0000-00000000c0e' || e.sesion)::uuid
  where r.estado is distinct from e.estado;
  if v_mal is not null then
    raise exception 'Concurrencia: %', v_mal;
  end if;
  if exists (
    select 1 from public.reservas r
    where r.gym_id = '00000000-0000-0000-0000-0000000000c0' and r.estado = 'reservada'
    group by r.miembro_id, r.fecha_local having count(*) > 1
  ) then
    raise exception 'Concurrencia: alguien quedó con dos clases el mismo día';
  end if;
  raise notice 'Concurrencia: todo en orden';
end;
$$;
