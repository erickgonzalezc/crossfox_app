-- F3-09: el coach ve quién va a cada clase del gym, y la ficha de salud y los
-- contactos de emergencia solo de quien tiene una reserva de ayer a 7 días.
begin;
create extension if not exists pgtap with schema extensions;

select plan(10);

insert into auth.users (id, email)
select ('00000000-0000-0000-0000-00000000a0' || n)::uuid, 'u' || n || '@a.test'
from unnest(array['01','02','03','04','05','97','98']) as n;
insert into auth.users (id, email) values ('00000000-0000-0000-0000-00000000b098', 'coach@b.test');

insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre)
select ('00000000-0000-0000-0000-0000000a00' || x.n)::uuid, '00000000-0000-0000-0000-0000000000a0',
       ('00000000-0000-0000-0000-00000000a0' || x.n)::uuid, x.roles::text[], 'activo', x.nombre
from (values
  ('01', '{atleta}', 'Ana'),    -- reserva mañana, en una clase de otro coach
  ('02', '{atleta}', 'Beto'),   -- sin reservas
  ('03', '{atleta}', 'Caro'),   -- reserva en 10 días
  ('04', '{atleta}', 'Dani'),   -- reserva cancelada mañana
  ('05', '{atleta}', 'Eli'),    -- fue ayer
  ('97', '{coach}', 'Otro coach'),
  ('98', '{coach}', 'Coach')
) as x(n, roles, nombre);
insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre) values
  ('00000000-0000-0000-0000-0000000b0098', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b098', '{coach}', 'activo', 'Coach B');

insert into public.fichas_salud (miembro_id, gym_id, lesiones)
select id, gym_id, 'Rodilla' from public.miembros where roles = '{atleta}';
insert into public.contactos_emergencia (gym_id, miembro_id, nombre, telefono)
select gym_id, id, 'Contacto', '88888888' from public.miembros where roles = '{atleta}';

insert into public.tipos_clase (id, gym_id, nombre) values
  ('00000000-0000-0000-0000-00000000a0c1', '00000000-0000-0000-0000-0000000000a0', 'CrossFit');

-- s1 mañana con el otro coach, s2 en 10 días sin coach, s3 ayer sin coach.
insert into public.sesiones (id, gym_id, tipo_clase_id, coach_id, fecha_local, inicia_en, termina_en, cupo)
select ('00000000-0000-0000-0000-00000000a0e' || x.n)::uuid, '00000000-0000-0000-0000-0000000000a0',
       '00000000-0000-0000-0000-00000000a0c1', x.coach::uuid,
       privado.hoy('00000000-0000-0000-0000-0000000000a0') + x.dia,
       now() + make_interval(days => x.dia), now() + make_interval(days => x.dia) + interval '1 hour', 10
from (values ('1', 1, '00000000-0000-0000-0000-0000000a0097'), ('2', 10, null), ('3', -1, null)) as x(n, dia, coach);

insert into public.reservas (gym_id, sesion_id, miembro_id, fecha_local, estado, cancelada_en)
select s.gym_id, s.id, ('00000000-0000-0000-0000-0000000a000' || x.m)::uuid, s.fecha_local, x.estado,
       case when x.estado = 'cancelada' then now() end
from (values ('1', '1', 'reservada'), ('2', '3', 'reservada'), ('1', '4', 'cancelada'), ('3', '5', 'asistio')) as x(s, m, estado)
join public.sesiones s on s.id = ('00000000-0000-0000-0000-00000000a0e' || x.s)::uuid;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a098","role":"authenticated"}', true);

-- Quién va a cada clase: todas las del gym, también las de otro coach o sin coach.
select is(
  (select string_agg(m.nombre, ', ' order by m.nombre)
   from public.reservas r join public.miembros m on m.id = r.miembro_id
   where r.estado <> 'cancelada'),
  'Ana, Caro, Eli',
  'el coach ve quién va a cada clase del gym, tenga o no coach asignado'
);

select lives_ok($$ select * from public.leer_ficha_salud('00000000-0000-0000-0000-0000000a0001') $$,
  'lee la ficha de quien viene mañana, aunque la clase sea de otro coach');
select lives_ok($$ select * from public.leer_ficha_salud('00000000-0000-0000-0000-0000000a0005') $$,
  'y la de quien vino ayer');
select throws_ok($$ select * from public.leer_ficha_salud('00000000-0000-0000-0000-0000000a0002') $$,
  '42501', null, 'no la de quien no tiene reservas');
select throws_ok($$ select * from public.leer_ficha_salud('00000000-0000-0000-0000-0000000a0003') $$,
  '42501', null, 'ni la de quien reservó en más de 7 días');
select throws_ok($$ select * from public.leer_ficha_salud('00000000-0000-0000-0000-0000000a0004') $$,
  '42501', null, 'ni la de quien canceló');

select is(
  (select string_agg(m.nombre, ', ' order by m.nombre)
   from public.contactos_emergencia c join public.miembros m on m.id = c.miembro_id),
  'Ana, Eli',
  'los contactos de emergencia, solo de quien viene a entrenar'
);

reset role;
select is(
  (select count(*) from public.auditoria where accion = 'leer_ficha_salud'),
  2::bigint, 'cada ficha que el coach lee queda en la auditoría'
);
set local role authenticated;

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000b098","role":"authenticated"}', true);
select throws_ok($$ select * from public.leer_ficha_salud('00000000-0000-0000-0000-0000000a0001') $$,
  '42501', null, 'el coach de otro gym no lee la ficha');
select is((select count(*) from public.reservas), 0::bigint, 'ni ve las reservas de este gym');

select * from finish();
rollback;
