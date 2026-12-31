-- F7-01 a F7-03: resultados del WOD. Cada atleta guarda el suyo; otro atleta
-- no lo lee; coach y admin sí; se exporta y se borra con la cuenta.
begin;
create extension if not exists pgtap with schema extensions;

select plan(20);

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

-- WOD de hoy y de mañana en el gym A; uno de hoy en el gym B.
insert into public.wods (id, gym_id, fecha, titulo, descripcion, formato) values
  ('00000000-0000-0000-0000-00000000f001', '00000000-0000-0000-0000-0000000000a0',
   privado.hoy('00000000-0000-0000-0000-0000000000a0'), 'Fran', '21-15-9', 'for_time'),
  ('00000000-0000-0000-0000-00000000f002', '00000000-0000-0000-0000-0000000000a0',
   privado.hoy('00000000-0000-0000-0000-0000000000a0') + 1, 'Mañana', 'Sorpresa', 'amrap'),
  ('00000000-0000-0000-0000-00000000f003', '00000000-0000-0000-0000-0000000000b0',
   privado.hoy('00000000-0000-0000-0000-0000000000b0'), 'Cindy', '20 min', 'amrap');

set local role anon;
select throws_ok($$ select * from public.resultados $$, '42501', null, 'sin sesión no se leen');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);

select throws_ok(
  $$ insert into public.resultados (gym_id, miembro_id, wod_id, tiempo_seg)
     values ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-00000000f001', 300) $$,
  '42501', null, 'nadie escribe la tabla directo'
);
select lives_ok(
  $$ select public.guardar_resultado('00000000-0000-0000-0000-00000000f001', 'rx', 312, null, null, 43, null, '  Duro  ') $$,
  'Ana guarda su resultado de hoy'
);
select is(
  (select row(tiempo_seg, peso, notas, escala)::text from public.resultados),
  row(312, 43.00::numeric(6, 2), 'Duro', 'rx')::text,
  'se guarda lo que mandó, con las notas sin espacios de más'
);
select lives_ok(
  $$ select public.guardar_resultado('00000000-0000-0000-0000-00000000f001', 'scaled', null, 9, 12, null, null, '') $$,
  'guardarlo otra vez lo corrige'
);
select is(
  (select row(count(*), max(escala), max(rondas), max(reps), max(tiempo_seg))::text from public.resultados),
  row(1::bigint, 'scaled', 9, 12, null::int)::text,
  'sigue habiendo un solo resultado, ya corregido'
);
select throws_ok(
  $$ select public.guardar_resultado('00000000-0000-0000-0000-00000000f002', 'rx', 300, null, null, null, null, '') $$,
  'P0001', 'Ese WOD todavía no se hace', 'no se anota el WOD de mañana'
);
select throws_ok(
  $$ select public.guardar_resultado('00000000-0000-0000-0000-00000000f003', 'rx', 300, null, null, null, null, '') $$,
  'P0001', 'El WOD no es de tu gym', 'ni el de otro gym'
);
select throws_ok(
  $$ select public.guardar_resultado('00000000-0000-0000-0000-00000000f001', 'rx', null, null, null, null, '  ', '') $$,
  'P0001', 'Anota al menos un dato del resultado', 'un resultado vacío no se guarda'
);
select throws_ok(
  $$ select public.guardar_resultado('00000000-0000-0000-0000-00000000f001', 'elite', 300, null, null, null, null, '') $$,
  'P0001', 'La escala es Rx o Scaled', 'la escala es Rx o Scaled'
);
select throws_ok(
  $$ select public.guardar_resultado('00000000-0000-0000-0000-00000000f001', 'rx', -5, null, null, null, null, '') $$,
  '23514', null, 'un tiempo negativo no se guarda'
);

-- Leo guarda el suyo y no ve el de Ana.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a002","role":"authenticated"}', true);
select lives_ok(
  $$ select public.guardar_resultado('00000000-0000-0000-0000-00000000f001', 'rx', 280, null, null, null, null, '') $$,
  'Leo guarda el suyo'
);
select is((select count(*) from public.resultados), 1::bigint, 'Leo solo ve su resultado, no el de Ana');
select throws_ok(
  $$ select public.borrar_resultado((select id from public.resultados r
       where r.miembro_id = '00000000-0000-0000-0000-0000000a0001')) $$,
  'P0001', 'No puedes borrar ese resultado', 'ni puede borrar el de Ana'
);

-- El coach ve los de su gym, pero no borra.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a098","role":"authenticated"}', true);
select is((select count(*) from public.resultados), 2::bigint, 'el coach ve los resultados de su gym');

-- Beto, de otro gym, no ve ninguno.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000b001","role":"authenticated"}', true);
select is((select count(*) from public.resultados), 0::bigint, 'otro gym no ve los resultados');

-- Ana exporta sus datos y borra el suyo.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select is(
  (select d -> 'resultados' -> 0 ->> 'wod' from (select public.exportar_mis_datos('00000000-0000-0000-0000-0000000000a0') as d) x),
  'Fran',
  'la exportación de datos incluye sus resultados'
);
select lives_ok(
  $$ select public.borrar_resultado((select id from public.resultados)) $$,
  'Ana borra su resultado'
);

-- Ana vuelve a anotarlo y pide borrar su cuenta: al aprobarla, sus resultados se van.
select public.guardar_resultado('00000000-0000-0000-0000-00000000f001', 'rx', 290, null, null, null, null, '');
select lives_ok($$ select public.pedir_eliminacion('00000000-0000-0000-0000-0000000000a0') $$, 'Ana pide borrar su cuenta');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a099","role":"authenticated"}', true);
select public.resolver_eliminacion((select id from public.solicitudes_datos where tipo = 'eliminar'), true);
select is(
  (select array_agg(miembro_id) from public.resultados),
  array['00000000-0000-0000-0000-0000000a0002'::uuid],
  'al aprobar la eliminación de Ana se borran sus resultados y quedan los de Leo'
);

select * from finish();
rollback;
