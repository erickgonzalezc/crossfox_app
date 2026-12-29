-- F4-09: el catálogo del equipamiento. El admin lo escribe, el coach lo lee y
-- el atleta no lo ve.
begin;
create extension if not exists pgtap with schema extensions;

select plan(10);

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-00000000a001', 'atleta@a.test'),
  ('00000000-0000-0000-0000-00000000a002', 'coach@a.test'),
  ('00000000-0000-0000-0000-00000000a003', 'admin@a.test'),
  ('00000000-0000-0000-0000-00000000b003', 'admin@b.test');
insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b');
insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre) values
  ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a001', '{atleta}', 'activo', 'Atleta'),
  ('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a002', '{coach}', 'activo', 'Coach'),
  ('00000000-0000-0000-0000-0000000a0003', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a003', '{admin}', 'activo', 'Admin'),
  ('00000000-0000-0000-0000-0000000b0003', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b003', '{admin}', 'activo', 'Admin B');

set local role authenticated;

-- Admin
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a003","role":"authenticated"}', true);
select lives_ok(
  $$ insert into public.equipos (id, gym_id, categoria, nombre, peso, unidad, cantidad) values
       ('00000000-0000-0000-0000-00000000a0e1', '00000000-0000-0000-0000-0000000000a0', 'barra', 'Barra de hombre', 45, 'lb', 6) $$,
  'el admin agrega barras'
);
select lives_ok(
  $$ update public.equipos set cantidad = 8 where id = '00000000-0000-0000-0000-00000000a0e1' $$,
  'el admin cambia la cantidad'
);
select throws_ok(
  $$ insert into public.equipos (gym_id, categoria, nombre, peso, unidad) values
       ('00000000-0000-0000-0000-0000000000a0', 'barra', 'Barra', 20, 'oz') $$,
  '23514', null, 'la unidad es kg o lb'
);
select throws_ok(
  $$ insert into public.equipos (gym_id, categoria, nombre) values
       ('00000000-0000-0000-0000-0000000000a0', 'bicicleta', 'Bici') $$,
  '23514', null, 'la categoría es una de las del catálogo'
);

-- Coach: lee, no escribe.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a002","role":"authenticated"}', true);
select is((select cantidad from public.equipos where id = '00000000-0000-0000-0000-00000000a0e1'), 8, 'el coach lee el equipamiento');
select throws_ok(
  $$ insert into public.equipos (gym_id, categoria, nombre) values ('00000000-0000-0000-0000-0000000000a0', 'otro', 'Cuerda') $$,
  '42501', null, 'el coach no agrega'
);
delete from public.equipos where id = '00000000-0000-0000-0000-00000000a0e1';
update public.equipos set cantidad = 0 where id = '00000000-0000-0000-0000-00000000a0e1';

-- Atleta: no ve nada.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select is((select count(*) from public.equipos)::int, 0, 'el atleta no ve el equipamiento');

-- Admin de otro gym: ni lo ve ni lo agrega en el gym A.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000b003","role":"authenticated"}', true);
select is((select count(*) from public.equipos)::int, 0, 'el admin de otro gym no ve el del gym A');
select throws_ok(
  $$ insert into public.equipos (gym_id, categoria, nombre) values ('00000000-0000-0000-0000-0000000000a0', 'otro', 'Cuerda') $$,
  '42501', null, 'ni lo agrega'
);

-- El coach no borró ni cambió nada.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a003","role":"authenticated"}', true);
select is((select cantidad from public.equipos where id = '00000000-0000-0000-0000-00000000a0e1'), 8, 'lo del coach no tuvo efecto');

select * from finish();
rollback;
