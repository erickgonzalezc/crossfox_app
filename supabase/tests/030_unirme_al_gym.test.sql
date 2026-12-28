-- F1-01 y F1-11: unirme_al_gym agrega a quien tiene sesión y el código
-- vigente del gym como atleta pendiente.
begin;
create extension if not exists pgtap with schema extensions;

select plan(13);

insert into auth.users (id, email, email_confirmed_at) values
  ('00000000-0000-0000-0000-00000000c001', 'nueva@c.test', now()),
  ('00000000-0000-0000-0000-00000000c002', 'sin-confirmar@c.test', null),
  ('00000000-0000-0000-0000-00000000c003', 'inactiva@c.test', now());

insert into public.gyms (id, nombre, slug, codigo_registro) values
  ('00000000-0000-0000-0000-0000000000c0', 'Gym C', 'gym-c', 'CODIGOC234'),
  ('00000000-0000-0000-0000-0000000000d0', 'Gym D', 'gym-d', null);

insert into public.miembros (gym_id, usuario_id, estado) values
  ('00000000-0000-0000-0000-0000000000c0', '00000000-0000-0000-0000-00000000c003', 'inactivo');

-- Persona con el correo confirmado
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000c001","role":"authenticated"}', true);

select throws_ok(
  $$select public.unirme_al_gym('gym-c', 'OTRO-CODIGO', 'Ana', 'Mora')$$,
  '22023', null, 'sin el código vigente no puede unirse'
);
select throws_ok(
  $$select public.unirme_al_gym('gym-d', '', 'Ana', 'Mora')$$,
  '22023', null, 'un gym sin código no acepta registros'
);
select lives_ok(
  $$select public.unirme_al_gym('gym-c', ' codigoc 234 ', '  Ana  ', 'Mora')$$,
  'con el código (sin importar espacios ni mayúsculas) se une al gym'
);
select results_eq(
  'select roles, estado, nombre, apellidos from public.miembros',
  $$values (array['atleta'], 'pendiente', 'Ana', 'Mora')$$,
  'queda como atleta pendiente, con el nombre sin espacios de más'
);
select lives_ok(
  $$select public.unirme_al_gym('gym-c', 'CODIGO-VIEJO', 'Otro', 'Nombre')$$,
  'quien ya es miembro no necesita el código: unirse dos veces no da error'
);
select results_eq(
  'select count(*)::int, min(nombre) from public.miembros',
  $$values (1, 'Ana')$$,
  'unirse dos veces no duplica la fila ni cambia el nombre'
);
select throws_ok(
  $$select public.unirme_al_gym('no-existe', 'CODIGOC234', 'Ana', 'Mora')$$,
  'P0002', null, 'un gym que no existe da error'
);

-- Persona sin confirmar el correo
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000c002","role":"authenticated"}', true);
select throws_ok(
  $$select public.unirme_al_gym('gym-c', 'CODIGOC234', 'Sin', 'Confirmar')$$,
  '42501', null, 'sin correo confirmado no puede unirse'
);

-- Miembro inactivo
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000c003","role":"authenticated"}', true);
select lives_ok(
  $$select public.unirme_al_gym('gym-c', 'CODIGOC234', 'Inactiva', 'Vuelve')$$,
  'un miembro inactivo puede llamar la función'
);

reset role;

select is(
  (select estado from public.miembros where usuario_id = '00000000-0000-0000-0000-00000000c003'),
  'inactivo',
  'pero no se reactiva solo: lo decide el admin'
);
select ok(
  to_regprocedure('public.unirme_al_gym(text, text, text)') is null,
  'la versión sin código ya no existe'
);
select ok(
  not has_function_privilege('anon', 'public.unirme_al_gym(text, text, text, text)', 'execute'),
  'anon no puede ejecutar unirme_al_gym'
);

set local role anon;
select throws_ok(
  $$select public.unirme_al_gym('gym-c', 'CODIGOC234', 'Anon', 'Imo')$$,
  '42501', null, 'una llamada sin sesión se rechaza'
);
reset role;

select * from finish();
rollback;
