-- F4-06: el catálogo de movimientos y los movimientos de cada WOD.
begin;
create extension if not exists pgtap with schema extensions;

select plan(15);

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

select is(
  (select count(*) from public.movimientos where gym_id = '00000000-0000-0000-0000-0000000000a0')::int, 54,
  'un gym nuevo recibe el catálogo inicial'
);
do $$ begin perform privado.cargar_movimientos('00000000-0000-0000-0000-0000000000a0'); end $$;
select is(
  (select count(*) from public.movimientos where gym_id = '00000000-0000-0000-0000-0000000000a0')::int, 54,
  'cargarlo otra vez no repite movimientos'
);

-- Un WOD de hoy y uno de dentro de 5 días.
insert into public.wods (id, gym_id, fecha, titulo, descripcion) values
  ('00000000-0000-0000-0000-00000000a0f1', '00000000-0000-0000-0000-0000000000a0', (now() at time zone 'America/Costa_Rica')::date, 'Hoy', 'X'),
  ('00000000-0000-0000-0000-00000000a0f2', '00000000-0000-0000-0000-0000000000a0', (now() at time zone 'America/Costa_Rica')::date + 5, 'Futuro', 'X');

create temp table ids as
select
  (select id from public.movimientos where gym_id = '00000000-0000-0000-0000-0000000000a0' and nombre = 'Back squat') as squat,
  (select id from public.movimientos where gym_id = '00000000-0000-0000-0000-0000000000a0' and nombre = 'Burpee') as burpee,
  (select id from public.movimientos where gym_id = '00000000-0000-0000-0000-0000000000b0' and nombre = 'Burpee') as burpee_b;
grant select on ids to authenticated;

set local role authenticated;

-- Coach
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a002","role":"authenticated"}', true);
select lives_ok(
  $$ insert into public.movimientos (gym_id, nombre, categoria, medida) values
       ('00000000-0000-0000-0000-0000000000a0', 'Zercher squat', 'fuerza', 'peso') $$,
  'el coach agrega un movimiento'
);
select throws_ok(
  $$ insert into public.movimientos (gym_id, nombre) values ('00000000-0000-0000-0000-0000000000a0', ' back SQUAT ') $$,
  '23505', null, 'el nombre no se repite, sin importar mayúsculas ni espacios'
);
select lives_ok(
  format($$ select public.guardar_movimientos_wod('00000000-0000-0000-0000-00000000a0f1', '[
    {"movimiento_id": "%s", "parte": "fuerza", "prescripcion": "5x5 al 75%%"},
    {"movimiento_id": "%s", "parte": "wod", "prescripcion": "21-15-9"},
    {"movimiento_id": "%s", "parte": "wod", "prescripcion": "  "}
  ]') $$, (select squat from ids), (select burpee from ids), (select squat from ids)),
  'el coach guarda los movimientos del WOD'
);
select is(
  (select string_agg(parte || orden || ':' || prescripcion, ', ' order by parte, orden)
   from public.wod_movimientos where wod_id = '00000000-0000-0000-0000-00000000a0f1'),
  'fuerza1:5x5 al 75%, wod1:21-15-9, wod2:',
  'quedan en orden dentro de cada parte'
);
do $$ begin perform public.guardar_movimientos_wod('00000000-0000-0000-0000-00000000a0f2', format('[{"movimiento_id": "%s", "parte": "wod"}]', (select burpee from ids))::jsonb); end $$;
do $$ begin perform public.guardar_movimientos_wod('00000000-0000-0000-0000-00000000a0f1', format('[{"movimiento_id": "%s", "parte": "wod", "prescripcion": "50"}]', (select burpee from ids))::jsonb); end $$;
select is(
  (select count(*) from public.wod_movimientos where wod_id = '00000000-0000-0000-0000-00000000a0f1')::int, 1,
  'guardar otra vez reemplaza la lista'
);
select throws_ok(
  format($$ select public.guardar_movimientos_wod('00000000-0000-0000-0000-00000000a0f1', '[{"movimiento_id": "%s", "parte": "wod"}]') $$,
    (select burpee_b from ids)),
  '23503', null, 'no se usa un movimiento de otro gym'
);
delete from public.movimientos where nombre = 'Zercher squat';
select is((select count(*) from public.movimientos where nombre = 'Zercher squat')::int, 1, 'el coach no borra movimientos');

-- Atleta: lee el catálogo y los movimientos del WOD de hoy, no los del futuro.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select is((select count(*) from public.movimientos)::int, 55, 'el atleta lee el catálogo de su gym');
select is(
  (select string_agg(wod_id::text, ',') from public.wod_movimientos),
  '00000000-0000-0000-0000-00000000a0f1',
  'y los movimientos del WOD de hoy, no los de un WOD futuro'
);
select throws_ok(
  $$ select public.guardar_movimientos_wod('00000000-0000-0000-0000-00000000a0f1', '[]') $$,
  '42501', null, 'el atleta no cambia los movimientos del WOD'
);
select throws_ok(
  $$ insert into public.movimientos (gym_id, nombre) values ('00000000-0000-0000-0000-0000000000a0', 'Inventado') $$,
  '42501', null, 'ni agrega movimientos'
);

-- Coach de otro gym.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000b002","role":"authenticated"}', true);
select throws_ok(
  $$ select public.guardar_movimientos_wod('00000000-0000-0000-0000-00000000a0f1', '[]') $$,
  '42501', null, 'el coach de otro gym no toca el WOD del gym A'
);

-- Admin: un movimiento que usa un WOD no se borra (se desactiva).
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a003","role":"authenticated"}', true);
select throws_ok(
  format($$ delete from public.movimientos where id = '%s' $$, (select burpee from ids)),
  '23503', null, 'un movimiento en uso no se borra'
);

select * from finish();
rollback;
