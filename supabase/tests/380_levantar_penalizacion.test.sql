-- F5-04: el admin levanta una penalización y queda en el historial.
begin;
create extension if not exists pgtap with schema extensions;

select plan(11);

insert into auth.users (id, email)
select ('00000000-0000-0000-0000-00000000a0' || n)::uuid, 'u' || n || '@a.test'
from unnest(array['01','98','99']) as n;
insert into auth.users (id, email) values ('00000000-0000-0000-0000-00000000b099', 'admin@b.test');

insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre)
select ('00000000-0000-0000-0000-0000000a00' || x.n)::uuid, '00000000-0000-0000-0000-0000000000a0',
       ('00000000-0000-0000-0000-00000000a0' || x.n)::uuid, x.roles::text[], 'activo', x.nombre
from (values ('01', '{atleta}', 'Ana'), ('98', '{coach}', 'Coach'), ('99', '{admin}', 'Admin')) as x(n, roles, nombre);
insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre) values
  ('00000000-0000-0000-0000-0000000b0099', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b099', '{admin}', 'activo', 'Admin B');

insert into public.penalizaciones (id, gym_id, miembro_id, fecha) values
  ('00000000-0000-0000-0000-0000000d0001', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0001',
   (now() at time zone 'America/Costa_Rica')::date);

set local role authenticated;

-- El atleta, el coach y el admin de otro gym no la levantan.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select throws_ok(
  $$ select public.levantar_penalizacion('00000000-0000-0000-0000-0000000d0001', 'Avisó tarde') $$,
  'P0001', 'Solo el admin levanta penalizaciones', 'el atleta no levanta su penalización'
);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a098","role":"authenticated"}', true);
select throws_ok(
  $$ select public.levantar_penalizacion('00000000-0000-0000-0000-0000000d0001', 'Avisó tarde') $$,
  'P0001', 'Solo el admin levanta penalizaciones', 'el coach tampoco'
);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000b099","role":"authenticated"}', true);
select throws_ok(
  $$ select public.levantar_penalizacion('00000000-0000-0000-0000-0000000d0001', 'Avisó tarde') $$,
  'P0001', 'Solo el admin levanta penalizaciones', 'ni el admin de otro gym'
);

-- El admin del gym: con motivo.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a099","role":"authenticated"}', true);
select throws_ok(
  $$ select public.levantar_penalizacion('00000000-0000-0000-0000-0000000d0001', '   ') $$,
  'P0001', 'Escribe el motivo (hasta 300 caracteres)', 'sin motivo no se levanta'
);
select lives_ok(
  $$ select public.levantar_penalizacion('00000000-0000-0000-0000-0000000d0001', '  Avisó tarde por una emergencia ') $$,
  'el admin la levanta'
);
select is(
  (select levantada_por::text || '|' || motivo_levantamiento from public.penalizaciones
   where id = '00000000-0000-0000-0000-0000000d0001' and levantada_en is not null),
  '00000000-0000-0000-0000-0000000a0099|Avisó tarde por una emergencia',
  'queda quién la levantó y por qué'
);
select is((select count(*) from public.penalizaciones)::int, 1, 'no se borra: queda en el historial');
select throws_ok(
  $$ select public.levantar_penalizacion('00000000-0000-0000-0000-0000000d0001', 'Otra vez') $$,
  'P0001', 'Esta penalización ya se levantó', 'no se levanta dos veces'
);
select is(
  (select count(*) from public.auditoria where accion = 'levantar_penalizacion')::int, 1,
  'queda en la auditoría'
);
select throws_ok(
  $$ update public.penalizaciones set levantada_en = null $$,
  '42501', null, 'nadie escribe la tabla directo'
);

-- Ana ve que se la levantaron.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select is(
  (select count(*) from public.penalizaciones where levantada_en is not null)::int, 1,
  'el atleta ve su penalización levantada'
);

select * from finish();
rollback;
