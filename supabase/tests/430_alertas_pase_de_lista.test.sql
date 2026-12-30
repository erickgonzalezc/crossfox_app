-- F5-11: el coach ve las alertas de salud en el pase de lista sin abrir la
-- ficha completa.
begin;
create extension if not exists pgtap with schema extensions;

select plan(8);

insert into auth.users (id, email)
select ('00000000-0000-0000-0000-00000000a0' || n)::uuid, 'u' || n || '@a.test'
from unnest(array['01','02','03','04','98']) as n;
insert into auth.users (id, email) values ('00000000-0000-0000-0000-00000000b099', 'admin@b.test');

insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre)
select ('00000000-0000-0000-0000-0000000a00' || x.n)::uuid, '00000000-0000-0000-0000-0000000000a0',
       ('00000000-0000-0000-0000-00000000a0' || x.n)::uuid, x.roles::text[], 'activo', x.nombre
from (values ('01', '{atleta}', 'Ana'), ('02', '{atleta}', 'Beto'), ('03', '{atleta}', 'Caro'),
             ('04', '{atleta}', 'Dani'), ('98', '{coach}', 'Coach')) as x(n, roles, nombre);
insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre) values
  ('00000000-0000-0000-0000-0000000b0099', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b099', '{admin}', 'activo', 'Admin B');

-- Ana avisa al coach; Beto solo anotó una lesión; Caro no tiene nada; Dani
-- avisa pero canceló.
insert into public.fichas_salud (miembro_id, gym_id, lesiones, condiciones, alerta_coach) values
  ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0', 'Menisco', 'Asma', 'Rodilla izquierda: sin saltos'),
  ('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-0000000000a0', 'Hombro derecho', '', ''),
  ('00000000-0000-0000-0000-0000000a0003', '00000000-0000-0000-0000-0000000000a0', '', '', ''),
  ('00000000-0000-0000-0000-0000000a0004', '00000000-0000-0000-0000-0000000000a0', '', '', 'Embarazo');

insert into public.tipos_clase (id, gym_id, nombre) values
  ('00000000-0000-0000-0000-00000000a0c1', '00000000-0000-0000-0000-0000000000a0', 'CrossFit');
insert into public.sesiones (id, gym_id, tipo_clase_id, fecha_local, inicia_en, termina_en, cupo) values
  ('00000000-0000-0000-0000-00000000a0e1', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0c1',
   privado.hoy('00000000-0000-0000-0000-0000000000a0'), now() + interval '10 minutes', now() + interval '70 minutes', 10);

insert into public.reservas (gym_id, sesion_id, miembro_id, fecha_local, estado, cancelada_en)
select '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0e1', ('00000000-0000-0000-0000-0000000a000' || x.m)::uuid,
       privado.hoy('00000000-0000-0000-0000-0000000000a0'), x.estado, case when x.estado = 'cancelada' then now() end
from (values ('1', 'reservada'), ('2', 'reservada'), ('3', 'reservada'), ('4', 'cancelada')) as x(m, estado);

create temp table alertas as select * from public.alertas_sesion('00000000-0000-0000-0000-00000000a0e1') limit 0;
grant select, insert, delete on alertas to authenticated;

set local role authenticated;

-- El coach.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a098","role":"authenticated"}', true);
insert into alertas select * from public.alertas_sesion('00000000-0000-0000-0000-00000000a0e1');
select is((select count(*) from alertas)::int, 2, 'el coach ve dos alertas: quien no tiene nada o canceló no sale');
select is((select alerta from alertas where miembro_id = '00000000-0000-0000-0000-0000000a0001'), 'Rodilla izquierda: sin saltos',
  've la alerta que Ana escribió para el coach');
select is((select tiene_lesiones::text || '|' || tiene_condiciones::text from alertas where miembro_id = '00000000-0000-0000-0000-0000000a0001'),
  'true|true', 'y que su ficha tiene lesiones y condiciones');
select is((select coalesce(alerta, 'sin alerta') || '|' || tiene_lesiones::text from alertas where miembro_id = '00000000-0000-0000-0000-0000000a0002'),
  'sin alerta|true', 'de Beto sabe que tiene una lesión anotada, sin ver cuál');

-- Ni el atleta ni el admin de otro gym.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select is((select count(*) from public.alertas_sesion('00000000-0000-0000-0000-00000000a0e1'))::int, 0, 'el atleta no ve alertas');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000b099","role":"authenticated"}', true);
select is((select count(*) from public.alertas_sesion('00000000-0000-0000-0000-00000000a0e1'))::int, 0, 'ni el admin de otro gym');

set local role anon;
select throws_ok($$ select * from public.alertas_sesion('00000000-0000-0000-0000-00000000a0e1') $$, '42501', null,
  'sin sesión no se puede');
reset role;
select is((select count(*) from public.auditoria where accion = 'leer_ficha_salud')::int, 0,
  'ver las alertas no cuenta como leer la ficha');

select * from finish();
rollback;
