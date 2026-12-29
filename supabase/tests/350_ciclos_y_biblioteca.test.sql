-- F4-07: biblioteca de WOD (sin fecha), ciclos de programación y copiar_wod().
begin;
create extension if not exists pgtap with schema extensions;

select plan(16);

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-00000000a001', 'atleta@a.test'),
  ('00000000-0000-0000-0000-00000000a002', 'coach@a.test'),
  ('00000000-0000-0000-0000-00000000a003', 'admin@a.test'),
  ('00000000-0000-0000-0000-00000000b002', 'coach@b.test');
insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b');
insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre) values
  ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a001', '{atleta}', 'activo', 'Atleta'),
  ('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a002', '{coach}', 'activo', 'Coach'),
  ('00000000-0000-0000-0000-0000000a0003', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a003', '{admin}', 'activo', 'Admin'),
  ('00000000-0000-0000-0000-0000000b0002', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b002', '{coach}', 'activo', 'Coach B');

-- Fechas, antes de cambiar de rol: hoy en Costa Rica y el lunes de esta semana.
create temp table f as
select d as hoy, d - (extract(isodow from d)::int - 1) as lunes
from (select (now() at time zone 'America/Costa_Rica')::date as d) x;
grant select on f to authenticated;

create temp table mov as
select id from public.movimientos where gym_id = '00000000-0000-0000-0000-0000000000a0' and nombre = 'Thruster';
grant select on mov to authenticated;
create temp table copia (id uuid);
grant select, insert on copia to authenticated;

set local role authenticated;

-- Coach: la biblioteca.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a002","role":"authenticated"}', true);
select lives_ok(
  $$ insert into public.wods (id, gym_id, fecha, titulo, descripcion) values
       ('00000000-0000-0000-0000-00000000a0b1', '00000000-0000-0000-0000-0000000000a0', null, 'Fran', '21-15-9 thrusters y pull-ups'),
       ('00000000-0000-0000-0000-00000000a0b2', '00000000-0000-0000-0000-0000000000a0', null, 'Otro de biblioteca', 'X') $$,
  'la biblioteca guarda varios WOD sin fecha'
);
do $$ begin perform public.guardar_movimientos_wod('00000000-0000-0000-0000-00000000a0b1',
  format('[{"movimiento_id": "%s", "parte": "wod", "prescripcion": "43/29 kg"}]', (select id from mov))::jsonb); end $$;

-- Coach: un ciclo de 3 semanas que empieza este lunes.
select lives_ok(
  format($$ insert into public.ciclos_programacion (id, gym_id, nombre, inicio, semanas) values
       ('00000000-0000-0000-0000-00000000a0c9', '00000000-0000-0000-0000-0000000000a0', 'Fuerza', '%s', 3) $$, (select lunes from f)),
  'el coach crea un ciclo'
);
select throws_ok(
  format($$ insert into public.ciclos_programacion (gym_id, nombre, inicio, semanas) values
       ('00000000-0000-0000-0000-0000000000a0', 'Martes', '%s', 3) $$, (select lunes + 1 from f)),
  '23514', null, 'un ciclo empieza un lunes'
);

-- Usar Fran de la biblioteca hoy, dentro del ciclo.
select lives_ok(
  format($$ insert into copia select public.copiar_wod('00000000-0000-0000-0000-00000000a0b1', '%s', '00000000-0000-0000-0000-00000000a0c9') $$,
    (select hoy from f)),
  'el coach usa un WOD de la biblioteca en un día del ciclo'
);
select is(
  (select titulo || '|' || coalesce(ciclo_id::text, '-') from public.wods where id = (select id from copia)),
  'Fran|00000000-0000-0000-0000-00000000a0c9',
  'la copia queda en el ciclo'
);
select is(
  (select count(*) from public.wod_movimientos where wod_id = (select id from copia) and prescripcion = '43/29 kg')::int, 1,
  'y lleva sus movimientos'
);
select throws_ok(
  format($$ select public.copiar_wod('00000000-0000-0000-0000-00000000a0b2', '%s') $$, (select hoy from f)),
  '23505', null, 'ese día ya tiene WOD para todas las clases'
);
-- Repetirlo la semana siguiente.
select lives_ok(
  format($$ select public.copiar_wod('%s', '%s', '00000000-0000-0000-0000-00000000a0c9') $$, (select id from copia), (select hoy + 7 from f)),
  'repetir un WOD una semana después'
);
select throws_ok(
  $$ update public.wods set ciclo_id = '00000000-0000-0000-0000-00000000a0c9' where id = '00000000-0000-0000-0000-00000000a0b2' $$,
  '23514', null, 'un WOD de la biblioteca no es de ningún ciclo'
);

-- Atleta: ve el WOD de hoy, no la biblioteca ni los ciclos.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select is((select string_agg(titulo, ',') from public.wods), 'Fran', 'el atleta solo ve el WOD de hoy, no la biblioteca');
select is((select count(*) from public.ciclos_programacion)::int, 0, 'el atleta no ve los ciclos');
select throws_ok(
  format($$ select public.copiar_wod('%s', '%s') $$, (select id from copia), (select hoy + 30 from f)),
  '42501', null, 'el atleta no copia WODs'
);

-- Coach de otro gym.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000b002","role":"authenticated"}', true);
select throws_ok(
  $$ select public.copiar_wod('00000000-0000-0000-0000-00000000a0b1', null) $$,
  '42501', null, 'el coach de otro gym no copia los WOD del gym A'
);

-- El coach no borra ciclos; el admin sí, y sus WOD se quedan sin ciclo.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a002","role":"authenticated"}', true);
delete from public.ciclos_programacion where id = '00000000-0000-0000-0000-00000000a0c9';
select is((select count(*) from public.ciclos_programacion)::int, 1, 'el coach no borra ciclos');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a003","role":"authenticated"}', true);
delete from public.ciclos_programacion where id = '00000000-0000-0000-0000-00000000a0c9';
select is((select count(*) from public.ciclos_programacion)::int, 0, 'el admin borra el ciclo');
select is(
  (select count(*) from public.wods where titulo = 'Fran' and fecha is not null and ciclo_id is null)::int, 2,
  'sus WOD se quedan, sin ciclo'
);

select * from finish();
rollback;
