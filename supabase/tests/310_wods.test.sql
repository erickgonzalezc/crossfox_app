-- F4-01 y F4-03: el coach guarda un WOD completo, y el atleta no puede leer
-- uno futuro, ni con una consulta directa.
begin;
create extension if not exists pgtap with schema extensions;

select plan(15);

insert into auth.users (id, email)
select ('00000000-0000-0000-0000-00000000a0' || n)::uuid, 'u' || n || '@a.test'
from unnest(array['01','02','98','99']) as n;
insert into auth.users (id, email) values ('00000000-0000-0000-0000-00000000b099', 'admin@b.test');

insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre)
select ('00000000-0000-0000-0000-0000000a00' || x.n)::uuid, '00000000-0000-0000-0000-0000000000a0',
       ('00000000-0000-0000-0000-00000000a0' || x.n)::uuid, x.roles::text[], x.estado, x.nombre
from (values
  ('01', '{atleta}', 'activo', 'Ana'),
  ('02', '{atleta}', 'pendiente', 'Beto'),
  ('98', '{coach}', 'activo', 'Coach'),
  ('99', '{admin}', 'activo', 'Admin')
) as x(n, roles, estado, nombre);
insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre) values
  ('00000000-0000-0000-0000-0000000b0099', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b099', '{admin}', 'activo', 'Admin B');

insert into public.tipos_clase (id, gym_id, nombre) values
  ('00000000-0000-0000-0000-00000000a0c1', '00000000-0000-0000-0000-0000000000a0', 'CrossFit'),
  ('00000000-0000-0000-0000-00000000b0c1', '00000000-0000-0000-0000-0000000000b0', 'CrossFit B');

create temporary table f as select privado.hoy('00000000-0000-0000-0000-0000000000a0') as hoy;
grant select on f to authenticated;

set local role authenticated;

-- ---------------------------------------------------------------------------
-- El coach guarda WODs: ayer, hoy y mañana.
-- ---------------------------------------------------------------------------

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a098","role":"authenticated"}', true);
select lives_ok(
  $$ insert into public.wods (id, gym_id, fecha, titulo, calentamiento, fuerza_skill, formato, descripcion, rx, scaled, time_cap_min, notas, creado_por)
     select ('00000000-0000-0000-0000-00000000a0f' || x.n)::uuid, '00000000-0000-0000-0000-0000000000a0', f.hoy + x.dia,
            x.titulo, '3 rondas: 10 air squats, 200 m', 'Back squat 5x5 al 75 %', 'for_time',
            '21-15-9 thrusters y pull-ups', 'Thrusters 43/29 kg', 'Thrusters 30/20 kg, ring rows', 12, 'Mantener la técnica',
            '00000000-0000-0000-0000-0000000a0099'
     from f, (values ('1', -1, 'Ayer'), ('2', 0, 'Hoy'), ('3', 1, 'Mañana')) as x(n, dia, titulo) $$,
  'el coach guarda un WOD completo, también de días futuros'
);
reset role;
select is(
  (select formato || ' ' || time_cap_min || ' ' || (creado_por = '00000000-0000-0000-0000-0000000a0098')
   from public.wods where id = '00000000-0000-0000-0000-00000000a0f2'),
  'for_time 12 true',
  'queda firmado por quien lo creó, aunque la app mande otro creado_por'
);
set local role authenticated;

select is((select count(*) from public.wods), 3::bigint, 'el coach ve también el de mañana');
select throws_ok(
  $$ insert into public.wods (gym_id, fecha, titulo, descripcion)
     select '00000000-0000-0000-0000-0000000000a0', hoy, 'Otro', 'Otro WOD' from f $$,
  '23505', null, 'un solo WOD por día para todas las clases'
);
select lives_ok(
  $$ insert into public.wods (gym_id, tipo_clase_id, fecha, titulo, descripcion)
     select '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0c1', hoy, 'Solo CrossFit', 'WOD de CrossFit' from f $$,
  'y otro el mismo día para un tipo de clase'
);
select throws_ok(
  $$ insert into public.wods (gym_id, tipo_clase_id, fecha, titulo, descripcion)
     select '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000b0c1', hoy + 2, 'X', 'X' from f $$,
  '23503', null, 'el tipo de clase tiene que ser del gym'
);
select throws_ok(
  $$ insert into public.wods (gym_id, fecha, titulo, descripcion, formato)
     select '00000000-0000-0000-0000-0000000000a0', hoy + 3, 'X', 'X', 'tabata' from f $$,
  '23514', null, 'el formato es AMRAP, For Time, EMOM u otro'
);
select lives_ok(
  $$ update public.wods set titulo = 'Mañana (cambiado)' where id = '00000000-0000-0000-0000-00000000a0f3' $$,
  'el coach edita un WOD'
);
delete from public.wods where id = '00000000-0000-0000-0000-00000000a0f1';
select is(
  (select count(*) from public.wods where id = '00000000-0000-0000-0000-00000000a0f1'),
  1::bigint, 'pero no lo borra'
);

-- ---------------------------------------------------------------------------
-- F4-03: el atleta ve hasta hoy.
-- ---------------------------------------------------------------------------

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select is(
  (select string_agg(titulo, ', ' order by fecha, titulo) from public.wods),
  'Ayer, Hoy, Solo CrossFit',
  'el atleta ve los WOD de hoy y anteriores, nunca el de mañana'
);
select is(
  (select count(*) from public.wods where id = '00000000-0000-0000-0000-00000000a0f3'),
  0::bigint, 'ni pidiéndolo directo por su id'
);
select throws_ok(
  $$ insert into public.wods (gym_id, fecha, titulo, descripcion)
     select '00000000-0000-0000-0000-0000000000a0', hoy + 5, 'Mío', 'Mío' from f $$,
  '42501', null, 'el atleta no crea WODs'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a002","role":"authenticated"}', true);
select is((select count(*) from public.wods), 3::bigint, 'con la cuenta pendiente también ve el de hoy');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000b099","role":"authenticated"}', true);
select is((select count(*) from public.wods), 0::bigint, 'otro gym no ve ninguno');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a099","role":"authenticated"}', true);
delete from public.wods where id = '00000000-0000-0000-0000-00000000a0f1';
select is(
  (select count(*) from public.wods where id = '00000000-0000-0000-0000-00000000a0f1'),
  0::bigint, 'el admin borra un WOD'
);

select * from finish();
rollback;
