-- F7-06 a F7-08: el muro. Solo el staff publica; un resultado solo con el
-- permiso del atleta; todos los miembros leen y reaccionan; el admin oculta.
begin;
create extension if not exists pgtap with schema extensions;

select plan(25);

insert into auth.users (id, email)
select ('00000000-0000-0000-0000-00000000' || n)::uuid, n || '@a.test'
from unnest(array['a001', 'a002', 'a098', 'a099', 'b001']) as n;

insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre, apellidos) values
  ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a001', '{atleta}', 'activo', 'Ana', 'Mora'),
  ('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a002', '{atleta}', 'activo', 'Leo', null),
  ('00000000-0000-0000-0000-0000000a0098', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a098', '{coach}', 'activo', 'Coach', null),
  ('00000000-0000-0000-0000-0000000a0099', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a099', '{admin}', 'activo', 'Admin', null),
  ('00000000-0000-0000-0000-0000000b0001', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b001', '{atleta}', 'activo', 'Beto', null);

-- Ana dio permiso para publicar sus resultados; Leo no.
insert into public.consentimientos (gym_id, miembro_id, tipo, version_documento) values
  ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0001', 'publicar_resultados',
   privado.version_vigente('publicar_resultados'));

insert into public.wods (id, gym_id, fecha, titulo, descripcion, formato) values
  ('00000000-0000-0000-0000-00000000f001', '00000000-0000-0000-0000-0000000000a0',
   privado.hoy('00000000-0000-0000-0000-0000000000a0'), 'Fran', '21-15-9', 'for_time');

insert into public.resultados (id, gym_id, miembro_id, wod_id, escala, tiempo_seg, notas) values
  ('00000000-0000-0000-0000-00000000e001', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0001',
   '00000000-0000-0000-0000-00000000f001', 'rx', 245, 'Nota privada de Ana'),
  ('00000000-0000-0000-0000-00000000e002', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0002',
   '00000000-0000-0000-0000-00000000f001', 'rx', 260, '');

create temporary table pub (nombre text, id uuid);
grant select, insert on pub to authenticated;

set local role anon;
select throws_ok($$ select public.muro('00000000-0000-0000-0000-0000000000a0') $$, '42501', null, 'sin sesión no se lee el muro');
select throws_ok($$ select * from public.publicaciones $$, '42501', null, 'ni la tabla');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select throws_ok(
  $$ select public.publicar_en_muro('00000000-0000-0000-0000-0000000000a0', 'noticia', 'Hola') $$,
  'P0001', 'Solo coach y admin publican en el muro', 'un atleta no publica'
);
select is(jsonb_array_length(public.muro('00000000-0000-0000-0000-0000000000a0')), 0, 'el muro empieza vacío');

-- El coach publica.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a098","role":"authenticated"}', true);
select lives_ok(
  $$ insert into pub select 'noticia', public.publicar_en_muro('00000000-0000-0000-0000-0000000000a0', 'noticia', '  Llegaron barras nuevas  ') $$,
  'el coach publica una noticia'
);
select throws_ok(
  $$ select public.publicar_en_muro('00000000-0000-0000-0000-0000000000a0', 'evento', 'Competencia interna') $$,
  'P0001', 'El evento necesita una fecha', 'un evento sin fecha no se publica'
);
select lives_ok(
  $$ insert into pub select 'evento', public.publicar_en_muro('00000000-0000-0000-0000-0000000000a0', 'evento', 'Competencia interna',
       privado.hoy('00000000-0000-0000-0000-0000000000a0') + 10) $$,
  'el evento con fecha sí'
);
select throws_ok(
  $$ select public.publicar_en_muro('00000000-0000-0000-0000-0000000000a0', 'resultado', '', null, '00000000-0000-0000-0000-00000000e002') $$,
  'P0001', 'El atleta no dio permiso para publicar sus resultados', 'sin permiso de Leo no se destaca su resultado'
);
select lives_ok(
  $$ insert into pub select 'resultado', public.publicar_en_muro('00000000-0000-0000-0000-0000000000a0', 'resultado', '¡Gran Fran!', null,
       '00000000-0000-0000-0000-00000000e001') $$,
  'con permiso de Ana, sí'
);
select throws_ok(
  $$ select public.publicar_en_muro('00000000-0000-0000-0000-0000000000a0', 'resultado', '', null, '00000000-0000-0000-0000-00000000e001') $$,
  'P0001', 'Ese resultado ya está en el muro', 'un resultado se destaca una vez'
);
select is(
  (select string_agg(resultado_id::text || ':' || puede || ':' || (publicacion_id is not null), ',' order by resultado_id)
   from public.resultados_publicables('00000000-0000-0000-0000-0000000000a0', privado.hoy('00000000-0000-0000-0000-0000000000a0'))),
  '00000000-0000-0000-0000-00000000e001:true:true,00000000-0000-0000-0000-00000000e002:false:false',
  'resultados_publicables dice quién dio permiso y qué ya está publicado'
);

-- Leo lee el muro y reacciona.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a002","role":"authenticated"}', true);
select is(
  (select string_agg(p ->> 'tipo', ',' order by n) from jsonb_array_elements(public.muro('00000000-0000-0000-0000-0000000000a0')) with ordinality as x(p, n)),
  'resultado,evento,noticia',
  'Leo ve las tres publicaciones, de la más nueva a la más vieja'
);
select is(
  (select row(p -> 'resultado' ->> 'atleta', p -> 'resultado' ->> 'tiempo_seg', p -> 'resultado' ? 'notas', p ->> 'cuerpo')::text
   from jsonb_array_elements(public.muro('00000000-0000-0000-0000-0000000000a0')) p where p ->> 'tipo' = 'resultado'),
  row('Ana Mora', '245', false, '¡Gran Fran!')::text,
  'el resultado destacado trae el nombre de Ana y su tiempo, nunca sus notas'
);
select lives_ok(
  $$ select public.reaccionar((select id from pub where nombre = 'resultado'), 'fuego') $$,
  'Leo reacciona'
);
select lives_ok(
  $$ select public.reaccionar((select id from pub where nombre = 'resultado'), 'fuerza') $$,
  'y cambia de reacción'
);
select is(
  (select row(p -> 'reacciones' ->> 'fuego', p -> 'reacciones' ->> 'fuerza', p ->> 'mia')::text
   from jsonb_array_elements(public.muro('00000000-0000-0000-0000-0000000000a0')) p where p ->> 'tipo' = 'resultado'),
  row('0', '1', 'fuerza')::text,
  'una reacción por persona: la nueva reemplaza a la anterior'
);
select throws_ok(
  $$ select public.reaccionar((select id from pub where nombre = 'resultado'), 'corazon') $$,
  'P0001', 'Esa reacción no existe', 'solo las tres reacciones'
);
select throws_ok(
  $$ select public.borrar_publicacion((select id from pub where nombre = 'noticia')) $$,
  'P0001', 'Solo quien la publicó o el admin la borra', 'un atleta no borra publicaciones'
);

-- Moderación: solo el admin oculta.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a098","role":"authenticated"}', true);
select throws_ok(
  $$ select public.ocultar_publicacion((select id from pub where nombre = 'noticia'), true) $$,
  'P0001', 'Solo el admin oculta publicaciones', 'el coach no oculta'
);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a099","role":"authenticated"}', true);
select lives_ok(
  $$ select public.ocultar_publicacion((select id from pub where nombre = 'noticia'), true) $$,
  'el admin oculta la noticia'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a002","role":"authenticated"}', true);
select is(jsonb_array_length(public.muro('00000000-0000-0000-0000-0000000000a0')), 2, 'Leo ya no ve la noticia oculta');
select throws_ok(
  $$ select public.reaccionar((select id from pub where nombre = 'noticia'), 'fuego') $$,
  'P0001', 'No puedes reaccionar a esa publicación', 'ni puede reaccionarle'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a098","role":"authenticated"}', true);
select is(
  (select count(*)::int from jsonb_array_elements(public.muro('00000000-0000-0000-0000-0000000000a0')) p where (p ->> 'oculta')::boolean),
  1, 'el staff sigue viendo la oculta, marcada como oculta'
);

-- Ana retira su permiso: su resultado sale del muro.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select public.revocar_consentimiento('00000000-0000-0000-0000-0000000000a0', 'publicar_resultados');
select is(
  (select count(*)::int from jsonb_array_elements(public.muro('00000000-0000-0000-0000-0000000000a0')) p where p ->> 'tipo' = 'resultado'),
  0, 'al retirar el permiso, su resultado sale del muro'
);

-- Otro gym no lee este muro.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000b001","role":"authenticated"}', true);
select throws_ok(
  $$ select public.muro('00000000-0000-0000-0000-0000000000a0') $$,
  'P0001', 'No eres miembro de este gym', 'otro gym no lee el muro'
);

select * from finish();
rollback;
