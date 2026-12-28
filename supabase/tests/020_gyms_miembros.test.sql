-- F1-02: gyms y miembros. Criterio del plan: un atleta no puede leer datos de
-- otro atleta. Además: cada rol ve y cambia solo lo que dice la matriz de
-- docs/reglas-de-acceso.md, y nadie de un gym ve nada de otro.
begin;
create extension if not exists pgtap with schema extensions;

select plan(32);

-- ---------------------------------------------------------------------------
-- Datos de prueba: gym A con dos atletas, un coach, un admin y un inactivo;
-- gym B con un atleta. Todo se deshace al final (rollback).
-- ---------------------------------------------------------------------------

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-00000000a001', 'atleta1@a.test'),
  ('00000000-0000-0000-0000-00000000a002', 'atleta2@a.test'),
  ('00000000-0000-0000-0000-00000000a003', 'coach@a.test'),
  ('00000000-0000-0000-0000-00000000a004', 'admin@a.test'),
  ('00000000-0000-0000-0000-00000000a005', 'inactivo@a.test'),
  ('00000000-0000-0000-0000-00000000b001', 'atleta@b.test');

insert into public.gyms (id, nombre, slug, codigo_registro) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a', 'codigo-secreto-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b', 'codigo-secreto-b');

insert into public.miembros (gym_id, usuario_id, roles, estado, nombre) values
  ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a001', '{atleta}', 'activo', 'Atleta Uno'),
  ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a002', '{atleta}', 'activo', 'Atleta Dos'),
  ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a003', '{coach,atleta}', 'activo', 'Coach'),
  ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a004', '{admin}', 'activo', 'Admin'),
  ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a005', '{atleta}', 'inactivo', 'Inactivo'),
  ('00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b001', '{atleta}', 'activo', 'Atleta B');

-- ---------------------------------------------------------------------------
-- Restricciones de las tablas
-- ---------------------------------------------------------------------------

select throws_ok(
  $$insert into public.gyms (nombre, slug) values ('X', 'admin')$$,
  '23514', null, 'un slug reservado se rechaza'
);
select throws_ok(
  $$insert into public.gyms (nombre, slug, acento) values ('Gym X', 'gym-x', 'verde')$$,
  '23514', null, 'un acento que no es #RRGGBB se rechaza'
);
select throws_ok(
  $$insert into public.miembros (gym_id, usuario_id, roles)
    values ('00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000a001', '{dueno}')$$,
  '23514', null, 'un rol que no existe se rechaza'
);
select throws_ok(
  $$insert into public.miembros (gym_id, usuario_id)
    values ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a001')$$,
  '23505', null, 'una persona no puede estar dos veces en el mismo gym'
);
select is(
  privado.hoy('00000000-0000-0000-0000-0000000000a0'),
  (now() at time zone 'America/Costa_Rica')::date,
  'hoy() da la fecha en hora del gym'
);

-- ---------------------------------------------------------------------------
-- Atleta 1 (gym A)
-- ---------------------------------------------------------------------------

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);

select results_eq(
  'select usuario_id from public.miembros',
  $$values ('00000000-0000-0000-0000-00000000a001'::uuid)$$,
  'el atleta solo ve su propia fila de miembros'
);
select is_empty(
  $$select * from public.miembros where usuario_id = '00000000-0000-0000-0000-00000000a002'$$,
  'el atleta no puede leer los datos de otro atleta'
);
select results_eq(
  'select slug from public.gyms',
  $$values ('gym-a')$$,
  'el atleta ve su gym y ningún otro'
);
select isnt_empty(
  $$update public.miembros set nombre = 'Atleta Uno Editado'
    where usuario_id = '00000000-0000-0000-0000-00000000a001' returning id$$,
  'el atleta edita su nombre'
);
select throws_ok(
  $$update public.miembros set roles = '{admin}'
    where usuario_id = '00000000-0000-0000-0000-00000000a001'$$,
  '42501', null, 'el atleta no puede cambiarse los roles'
);
select throws_ok(
  $$update public.miembros set estado = 'activo'
    where usuario_id = '00000000-0000-0000-0000-00000000a001'$$,
  '42501', null, 'el atleta no puede cambiarse el estado'
);
select is_empty(
  $$update public.miembros set nombre = 'Hackeado'
    where usuario_id = '00000000-0000-0000-0000-00000000a002' returning id$$,
  'el atleta no puede editar a otro atleta'
);
select is_empty(
  $$update public.gyms set nombre = 'Hackeado' returning id$$,
  'el atleta no puede editar el gym'
);
select throws_ok(
  'select * from privado.latidos_reloj',
  '42501', null, 'el atleta no puede leer las tablas del esquema privado'
);

reset role;

-- ---------------------------------------------------------------------------
-- Coach (gym A)
-- ---------------------------------------------------------------------------

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a003","role":"authenticated"}', true);

select is(
  (select count(*)::int from public.miembros),
  5,
  'el coach ve a los 5 miembros de su gym'
);
select is_empty(
  $$select * from public.miembros where gym_id = '00000000-0000-0000-0000-0000000000b0'$$,
  'el coach no ve miembros de otro gym'
);
select is_empty(
  $$update public.miembros set nombre = 'Cambiado por coach'
    where usuario_id = '00000000-0000-0000-0000-00000000a001' returning id$$,
  'el coach no edita perfiles ajenos'
);
select is_empty(
  $$update public.gyms set nombre = 'Cambiado por coach' returning id$$,
  'el coach no edita el gym'
);

reset role;

-- ---------------------------------------------------------------------------
-- Admin (gym A)
-- ---------------------------------------------------------------------------

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a004","role":"authenticated"}', true);

select isnt_empty(
  $$update public.gyms set acento = '#FF7A45' returning id$$,
  'el admin cambia el acento de su gym'
);
select is_empty(
  $$update public.gyms set nombre = 'Hackeado' where id = '00000000-0000-0000-0000-0000000000b0' returning id$$,
  'el admin no edita otro gym'
);
select throws_ok(
  $$update public.gyms set codigo_registro = 'otro-codigo'$$,
  '42501', null, 'el código de registro no se edita directo'
);
select isnt_empty(
  $$update public.miembros set telefono = '8888-8888'
    where usuario_id = '00000000-0000-0000-0000-00000000a001' returning id$$,
  'el admin edita el perfil de un atleta de su gym'
);
select throws_ok(
  $$update public.miembros set roles = '{coach,atleta}'
    where usuario_id = '00000000-0000-0000-0000-00000000a001'$$,
  '42501', null, 'los roles no se cambian con un update directo, ni el admin'
);

reset role;

-- ---------------------------------------------------------------------------
-- Atleta de otro gym (B) e inactivo (A)
-- ---------------------------------------------------------------------------

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000b001","role":"authenticated"}', true);

select is_empty(
  $$select * from public.miembros where gym_id = '00000000-0000-0000-0000-0000000000a0'$$,
  'un atleta del gym B no ve miembros del gym A'
);
select is_empty(
  $$select id from public.gyms where id = '00000000-0000-0000-0000-0000000000a0'$$,
  'un atleta del gym B no ve el gym A'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a005","role":"authenticated"}', true);

select is_empty('select * from public.miembros', 'un miembro inactivo no ve ni su propia fila');
select is_empty('select id from public.gyms', 'un miembro inactivo no ve su gym');

reset role;

-- ---------------------------------------------------------------------------
-- Visitante sin sesión (anon)
-- ---------------------------------------------------------------------------

set local role anon;

select throws_ok('select * from public.miembros', '42501', null, 'anon no puede leer miembros');
select throws_ok('select * from public.gyms', '42501', null, 'anon no puede leer gyms');
select results_eq(
  $$select nombre, slug from public.gym_publico('gym-a')$$,
  $$values ('Gym A', 'gym-a')$$,
  'anon ve el nombre del gym por su slug'
);
select is_empty(
  $$select * from public.gym_publico('no-existe')$$,
  'un slug que no existe no devuelve nada'
);

reset role;

-- ---------------------------------------------------------------------------
-- Lo que no debe haber cambiado
-- ---------------------------------------------------------------------------

select results_eq(
  $$select nombre from public.miembros where usuario_id = '00000000-0000-0000-0000-00000000a002'$$,
  $$values ('Atleta Dos')$$,
  'el atleta 2 sigue con su nombre original'
);

select * from finish();
rollback;
