-- F1-11: el código de registro del gym. Criterio del plan: sin el enlace del
-- gym no se puede crear una cuenta. Además: solo el admin ve y cambia el
-- código, y al cambiarlo el anterior deja de servir.
begin;
create extension if not exists pgtap with schema extensions;

select plan(15);

insert into auth.users (id, email, email_confirmed_at) values
  ('00000000-0000-0000-0000-00000000e001', 'admin@e.test', now()),
  ('00000000-0000-0000-0000-00000000e002', 'coach@e.test', now()),
  ('00000000-0000-0000-0000-00000000e003', 'atleta@e.test', now()),
  ('00000000-0000-0000-0000-00000000e004', 'nueva@e.test', now());

insert into public.gyms (id, nombre, slug, codigo_registro) values
  ('00000000-0000-0000-0000-0000000000e0', 'Gym E', 'gym-e', 'CODIGOE234'),
  ('00000000-0000-0000-0000-0000000000f0', 'Gym F', 'gym-f', 'CODIGOF234');

insert into public.miembros (gym_id, usuario_id, roles, estado) values
  ('00000000-0000-0000-0000-0000000000e0', '00000000-0000-0000-0000-00000000e001', '{admin}', 'activo'),
  ('00000000-0000-0000-0000-0000000000e0', '00000000-0000-0000-0000-00000000e002', '{coach,atleta}', 'activo'),
  ('00000000-0000-0000-0000-0000000000e0', '00000000-0000-0000-0000-00000000e003', '{atleta}', 'activo');

-- ---------------------------------------------------------------------------
-- Sin sesión: /registro pregunta si el código sirve, sin poder leerlo
-- ---------------------------------------------------------------------------

set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);

select ok(public.codigo_registro_valido('gym-e', 'CODIGOE234'), 'el código vigente es válido');
select ok(public.codigo_registro_valido('gym-e', ' codigoe234 '), 'sin importar espacios ni mayúsculas');
select ok(not public.codigo_registro_valido('gym-e', 'CODIGOF234'), 'el código de otro gym no sirve');
select ok(not public.codigo_registro_valido('gym-e', ''), 'sin código no sirve');
select throws_ok(
  $$select public.mi_codigo_registro('00000000-0000-0000-0000-0000000000e0')$$,
  '42501', null, 'sin sesión no se lee el código'
);

reset role;

-- ---------------------------------------------------------------------------
-- Atleta y coach: no ven ni cambian el código
-- ---------------------------------------------------------------------------

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000e003","role":"authenticated"}', true);

select throws_ok(
  'select codigo_registro from public.gyms',
  '42501', null, 'el atleta no lee la columna del código'
);
select isnt_empty('select nombre, slug, acento from public.gyms', 'el atleta sí lee los demás datos de su gym');
select throws_ok(
  $$select public.mi_codigo_registro('00000000-0000-0000-0000-0000000000e0')$$,
  '42501', null, 'el atleta no lee el código con la función'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000e002","role":"authenticated"}', true);
select throws_ok(
  $$select public.rotar_codigo_registro('00000000-0000-0000-0000-0000000000e0')$$,
  '42501', null, 'el coach no cambia el código'
);

-- ---------------------------------------------------------------------------
-- Admin: lee y cambia el código de su gym, no el de otro
-- ---------------------------------------------------------------------------

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000e001","role":"authenticated"}', true);

select is(
  public.mi_codigo_registro('00000000-0000-0000-0000-0000000000e0'),
  'CODIGOE234',
  'el admin lee el código de su gym'
);
select throws_ok(
  $$select public.rotar_codigo_registro('00000000-0000-0000-0000-0000000000f0')$$,
  '42501', null, 'el admin no cambia el código de otro gym'
);
select matches(
  public.rotar_codigo_registro('00000000-0000-0000-0000-0000000000e0'),
  '^[A-HJ-KM-NP-Z2-9]{10}$',
  'el código nuevo tiene 10 caracteres fáciles de dictar'
);

reset role;

select isnt(
  (select codigo_registro from public.gyms where id = '00000000-0000-0000-0000-0000000000e0'),
  'CODIGOE234',
  'el código quedó cambiado'
);

-- ---------------------------------------------------------------------------
-- Persona nueva: el código anterior ya no sirve, el nuevo sí
-- ---------------------------------------------------------------------------

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000e004","role":"authenticated"}', true);

select throws_ok(
  $$select public.unirme_al_gym('gym-e', 'CODIGOE234', 'Nueva', 'Persona')$$,
  '22023', null, 'con el código anterior ya no puede unirse'
);

reset role;
create temporary table codigo_nuevo as
  select codigo_registro as codigo from public.gyms where id = '00000000-0000-0000-0000-0000000000e0';
grant select on codigo_nuevo to authenticated;
set local role authenticated;

select lives_ok(
  $$select public.unirme_al_gym('gym-e', (select codigo from codigo_nuevo), 'Nueva', 'Persona')$$,
  'con el código nuevo sí se une'
);

reset role;

select * from finish();
rollback;
