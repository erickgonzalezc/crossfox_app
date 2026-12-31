-- F4-10: programa personal (plan Strong program). El atleta con ese plan ve su
-- WOD del día y anota su resultado; los demás atletas no lo ven.
begin;
create extension if not exists pgtap with schema extensions;

select plan(22);

insert into auth.users (id, email)
select ('00000000-0000-0000-0000-00000000' || n)::uuid, n || '@a.test'
from unnest(array['a001', 'a002', 'a098', 'a099', 'b099']) as n;

insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre, apellidos) values
  ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a001', '{atleta}', 'activo', 'Ana', 'Strong'),
  ('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a002', '{atleta}', 'activo', 'Leo', ''),
  ('00000000-0000-0000-0000-0000000a0098', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a098', '{coach}', 'activo', 'Coach', ''),
  ('00000000-0000-0000-0000-0000000a0099', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a099', '{admin}', 'activo', 'Admin', ''),
  ('00000000-0000-0000-0000-0000000b0099', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b099', '{admin}', 'activo', 'Admin B', '');

create temporary table f as select privado.hoy('00000000-0000-0000-0000-0000000000a0') as hoy;
grant select on f to authenticated;

set local role authenticated;

-- ---------------------------------------------------------------------------
-- El admin crea el plan Strong program; la marca no se cambia después.
-- ---------------------------------------------------------------------------
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a099","role":"authenticated"}', true);
select lives_ok(
  $$ insert into public.planes (id, gym_id, nombre, precio, tipo_limite, vigencia, programa_personal) values
       ('00000000-0000-0000-0000-00000000d001', '00000000-0000-0000-0000-0000000000a0', 'Strong program', 35000, 'ilimitado', 1, true),
       ('00000000-0000-0000-0000-00000000d002', '00000000-0000-0000-0000-0000000000a0', 'Estudiante', 15000, 'ilimitado', 1, false) $$,
  'el admin crea un plan con programa personal y uno sin'
);
select throws_ok(
  $$ update public.planes set programa_personal = false where id = '00000000-0000-0000-0000-00000000d001' $$,
  '42501', null, 'el programa personal se elige al crear el plan y no cambia'
);
reset role;

-- Ana tiene el Strong program; Leo, el de estudiante.
insert into public.membresias (gym_id, miembro_id, plan_id, inicio) values
  ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-00000000d001',
   privado.hoy('00000000-0000-0000-0000-0000000000a0') - 1),
  ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-00000000d002',
   privado.hoy('00000000-0000-0000-0000-0000000000a0') - 1);
set local role authenticated;

-- ---------------------------------------------------------------------------
-- El coach ve quién tiene programa y le escribe su WOD.
-- ---------------------------------------------------------------------------
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a098","role":"authenticated"}', true);
select is(
  (select array_agg(nombre || ' · ' || plan_nombre) from public.atletas_con_programa('00000000-0000-0000-0000-0000000000a0', (select hoy from f))),
  array['Ana · Strong program'],
  'el coach ve que Ana tiene programa personal hoy; Leo no'
);
select is(
  (select count(*) from public.atletas_con_programa('00000000-0000-0000-0000-0000000000a0', (select hoy - 5 from f))),
  0::bigint,
  'antes de que empiece su membresía, no aparece'
);
select lives_ok(
  $$ insert into public.wods (id, gym_id, fecha, titulo, descripcion, formato, miembro_id)
     select x.id::uuid, '00000000-0000-0000-0000-0000000000a0', f.hoy + x.dia, x.titulo, 'Trabajo', 'otro', x.miembro::uuid
     from f, (values
       ('00000000-0000-0000-0000-00000000f001', 0, 'General de hoy', null),
       ('00000000-0000-0000-0000-00000000f002', 0, 'Programa de Ana', '00000000-0000-0000-0000-0000000a0001'),
       ('00000000-0000-0000-0000-00000000f003', 1, 'Ana mañana', '00000000-0000-0000-0000-0000000a0001')
     ) as x(id, dia, titulo, miembro) $$,
  'el mismo día conviven el WOD general y el personal de Ana'
);
select throws_ok(
  $$ insert into public.wods (gym_id, fecha, titulo, descripcion, miembro_id)
     select '00000000-0000-0000-0000-0000000000a0', hoy, 'Otro de Ana', 'x', '00000000-0000-0000-0000-0000000a0001' from f $$,
  '23505', null, 'Ana tiene un solo WOD personal por día'
);
select throws_ok(
  $$ insert into public.wods (gym_id, fecha, titulo, descripcion, miembro_id)
     values ('00000000-0000-0000-0000-0000000000a0', null, 'Sin fecha', 'x', '00000000-0000-0000-0000-0000000a0001') $$,
  '23514', null, 'un WOD personal tiene fecha (no va a la biblioteca)'
);
select throws_ok(
  $$ update public.wods set miembro_id = '00000000-0000-0000-0000-0000000a0002' where id = '00000000-0000-0000-0000-00000000f002' $$,
  '42501', null, 'un WOD personal no se pasa a otro atleta'
);
select is(
  (select count(*) from public.wods where miembro_id is not null),
  2::bigint,
  'el coach lee todos los personales, también los futuros'
);
select throws_ok(
  $$ select * from public.atletas_con_programa('00000000-0000-0000-0000-0000000000b0', current_date) $$,
  'P0001', 'Solo coach y admin', 'no ve los atletas de otro gym'
);

-- ---------------------------------------------------------------------------
-- Ana ve el suyo hasta hoy; Leo no lo ve, ni con consultas directas.
-- ---------------------------------------------------------------------------
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select is(
  (select array_agg(titulo order by titulo) from public.wods),
  array['General de hoy', 'Programa de Ana'],
  'Ana ve el general y su programa de hoy, no el de mañana'
);
select throws_ok(
  $$ select * from public.atletas_con_programa('00000000-0000-0000-0000-0000000000a0', current_date) $$,
  'P0001', 'Solo coach y admin', 'un atleta no consulta quién tiene programa'
);
select lives_ok(
  $$ select public.guardar_resultado('00000000-0000-0000-0000-00000000f002', 'rx', null, null, null, 100, null, '') $$,
  'Ana anota el resultado de su programa'
);
select throws_ok(
  $$ select public.guardar_resultado('00000000-0000-0000-0000-00000000f003', 'rx', 300, null, null, null, null, '') $$,
  'P0001', 'Ese WOD todavía no se hace', 'ni su programa de mañana'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a002","role":"authenticated"}', true);
select is(
  (select array_agg(titulo) from public.wods),
  array['General de hoy'],
  'Leo solo ve el WOD general'
);
select is(
  (select count(*) from public.wods where id = '00000000-0000-0000-0000-00000000f002'),
  0::bigint,
  'Leo no lee el programa de Ana ni pidiéndolo por id'
);
select throws_ok(
  $$ select public.guardar_resultado('00000000-0000-0000-0000-00000000f002', 'rx', 300, null, null, null, null, '') $$,
  'P0001', 'El WOD no es de tu gym', 'Leo no anota resultados en el programa de Ana'
);
select lives_ok(
  $$ select public.guardar_resultado('00000000-0000-0000-0000-00000000f001', 'rx', 300, null, null, null, null, '') $$,
  'Leo anota el general'
);

-- ---------------------------------------------------------------------------
-- Copiar, exportar y borrar la cuenta.
-- ---------------------------------------------------------------------------
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a098","role":"authenticated"}', true);
select public.copiar_wod('00000000-0000-0000-0000-00000000f002', (select hoy + 2 from f));
select public.copiar_wod('00000000-0000-0000-0000-00000000f002', null);
select is(
  (select miembro_id from public.wods where fecha = (select hoy + 2 from f)),
  '00000000-0000-0000-0000-0000000a0001'::uuid,
  'la copia de su programa a otro día sigue siendo de Ana'
);
select is(
  (select count(*) from public.wods where fecha is null and miembro_id is null and titulo = 'Programa de Ana'),
  1::bigint,
  'a la biblioteca va sin atleta'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select is(
  (select jsonb_path_query_array(d -> 'programa_personal', '$[*].titulo')
   from (select public.exportar_mis_datos('00000000-0000-0000-0000-0000000000a0') as d) x),
  '["Programa de Ana"]'::jsonb,
  'la exportación de Ana incluye su programa hasta hoy'
);
select public.pedir_eliminacion('00000000-0000-0000-0000-0000000000a0');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a099","role":"authenticated"}', true);
select public.resolver_eliminacion((select id from public.solicitudes_datos where tipo = 'eliminar'), true);
select is(
  (select array_agg(titulo order by titulo) from public.wods where fecha is not null),
  array['General de hoy'],
  'al aprobar la eliminación de Ana se borra su programa y queda el WOD general'
);

select * from finish();
rollback;
