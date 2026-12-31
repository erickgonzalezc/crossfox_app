-- F7-04: récords personales. Cada atleta anota los suyos; otro atleta no los
-- lee; coach y admin sí; la unidad sale del movimiento; se exportan y se
-- borran con la cuenta.
begin;
create extension if not exists pgtap with schema extensions;

select plan(19);

insert into auth.users (id, email)
select ('00000000-0000-0000-0000-00000000' || n)::uuid, n || '@a.test'
from unnest(array['a001', 'a002', 'a098', 'a099', 'b001']) as n;

insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre) values
  ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a001', '{atleta}', 'activo', 'Ana'),
  ('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a002', '{atleta}', 'activo', 'Leo'),
  ('00000000-0000-0000-0000-0000000a0098', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a098', '{coach}', 'activo', 'Coach'),
  ('00000000-0000-0000-0000-0000000a0099', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a099', '{admin}', 'activo', 'Admin'),
  ('00000000-0000-0000-0000-0000000b0001', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b001', '{atleta}', 'activo', 'Beto');

insert into public.movimientos (id, gym_id, nombre, medida) values
  ('00000000-0000-0000-0000-00000000c001', '00000000-0000-0000-0000-0000000000a0', 'Back squat prueba', 'peso'),
  ('00000000-0000-0000-0000-00000000c002', '00000000-0000-0000-0000-0000000000a0', 'Pull-up prueba', 'reps'),
  ('00000000-0000-0000-0000-00000000c003', '00000000-0000-0000-0000-0000000000b0', 'Deadlift prueba', 'peso');

create temporary table marca (id uuid);
grant select, insert on marca to authenticated;

set local role anon;
select throws_ok($$ select * from public.records_personales $$, '42501', null, 'sin sesión no se leen');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);

select throws_ok(
  $$ insert into public.records_personales (gym_id, miembro_id, movimiento_id, fecha, repeticiones, valor, unidad)
     values ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0001',
             '00000000-0000-0000-0000-00000000c001', current_date, 1, 100, 'kg') $$,
  '42501', null, 'nadie escribe la tabla directo'
);
select lives_ok(
  $$ insert into marca select public.guardar_marca('00000000-0000-0000-0000-00000000c001',
       privado.hoy('00000000-0000-0000-0000-0000000000a0') - 30, 1, 100, 'kg', '  Primera  ') $$,
  'Ana anota su 1RM de back squat'
);
select is(
  (select row(valor, repeticiones, unidad, notas)::text from public.records_personales),
  row(100.00::numeric(8, 2), 1, 'kg', 'Primera')::text,
  'se guarda lo que mandó, con las notas sin espacios de más'
);
select lives_ok(
  $$ select public.guardar_marca('00000000-0000-0000-0000-00000000c001',
       privado.hoy('00000000-0000-0000-0000-0000000000a0'), 1, 110, 'kg', '') $$,
  'y otra más reciente'
);
select lives_ok(
  $$ select public.guardar_marca('00000000-0000-0000-0000-00000000c002',
       privado.hoy('00000000-0000-0000-0000-0000000000a0'), null, 15, 'reps', '') $$,
  'y sus pull-ups, en repeticiones'
);
select lives_ok(
  $$ select public.guardar_marca('00000000-0000-0000-0000-00000000c001',
       privado.hoy('00000000-0000-0000-0000-0000000000a0') - 30, 1, 102.5, 'kg', 'corregida', (select id from marca)) $$,
  'corrige la primera'
);
select is(
  (select row(count(*), max(valor) filter (where notas = 'corregida'))::text from public.records_personales),
  row(3::bigint, 102.50::numeric(8, 2))::text,
  'corregir no crea otra marca'
);
select throws_ok(
  $$ select public.guardar_marca('00000000-0000-0000-0000-00000000c002', current_date, null, 15, 'kg', '') $$,
  'P0001', 'La unidad no corresponde al movimiento', 'las pull-ups no van en kilos'
);
select throws_ok(
  $$ select public.guardar_marca('00000000-0000-0000-0000-00000000c001', current_date, null, 100, 'kg', '') $$,
  '23514', null, 'una marca de peso necesita las repeticiones'
);
select throws_ok(
  $$ select public.guardar_marca('00000000-0000-0000-0000-00000000c001',
       privado.hoy('00000000-0000-0000-0000-0000000000a0') + 1, 1, 100, 'kg', '') $$,
  'P0001', 'La fecha no puede ser futura', 'no se anota una fecha futura'
);
select throws_ok(
  $$ select public.guardar_marca('00000000-0000-0000-0000-00000000c003', current_date, 1, 100, 'kg', '') $$,
  'P0001', 'El movimiento no es de tu gym', 'ni un movimiento de otro gym'
);

-- Leo no ve las de Ana ni las puede cambiar o borrar.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a002","role":"authenticated"}', true);
select is((select count(*) from public.records_personales), 0::bigint, 'Leo no ve las marcas de Ana');
select throws_ok(
  $$ select public.guardar_marca('00000000-0000-0000-0000-00000000c001', current_date, 1, 200, 'kg', '', (select id from marca)) $$,
  'P0001', 'Esa marca no es tuya', 'ni corrige una de Ana'
);
select throws_ok(
  $$ select public.borrar_marca((select id from marca)) $$,
  'P0001', 'Esa marca no es tuya', 'ni la borra'
);

-- El coach ve las de su gym.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a098","role":"authenticated"}', true);
select is((select count(*) from public.records_personales), 3::bigint, 'el coach ve las marcas de su gym');

-- Ana exporta, borra una y, al aprobarse su eliminación, se van todas.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select is(
  (select jsonb_array_length(d -> 'records') from (select public.exportar_mis_datos('00000000-0000-0000-0000-0000000000a0') as d) x),
  3,
  'la exportación de datos incluye sus marcas'
);
select lives_ok($$ select public.borrar_marca((select id from marca)) $$, 'Ana borra una marca');
select public.pedir_eliminacion('00000000-0000-0000-0000-0000000000a0');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a099","role":"authenticated"}', true);
select public.resolver_eliminacion((select id from public.solicitudes_datos where tipo = 'eliminar'), true);
select is((select count(*) from public.records_personales), 0::bigint, 'al aprobar la eliminación se borran sus marcas');

select * from finish();
rollback;
