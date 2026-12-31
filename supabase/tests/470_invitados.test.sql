-- F6-11: el staff agrega invitados a una clase de prueba. Ocupan un lugar del
-- cupo; al quitarlos, sube la lista de espera. Solo el staff los ve.
begin;
create extension if not exists pgtap with schema extensions;

select plan(16);

insert into auth.users (id, email)
select ('00000000-0000-0000-0000-00000000' || n)::uuid, n || '@a.test'
from unnest(array['a001', 'a002', 'a098', 'a099', 'b098']) as n;

insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre) values
  ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a001', '{atleta}', 'activo', 'Ana'),
  ('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a002', '{atleta}', 'activo', 'Fito'),
  ('00000000-0000-0000-0000-0000000a0098', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a098', '{coach}', 'activo', 'Coach'),
  ('00000000-0000-0000-0000-0000000a0099', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a099', '{admin}', 'activo', 'Admin'),
  ('00000000-0000-0000-0000-0000000b0098', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b098', '{coach}', 'activo', 'Beto');

-- Ana y Fito tienen el perfil completo y un plan, para reservar.
insert into public.fichas_salud (miembro_id, gym_id)
select ('00000000-0000-0000-0000-0000000a000' || n)::uuid, '00000000-0000-0000-0000-0000000000a0' from unnest(array['1', '2']) n;
insert into public.contactos_emergencia (gym_id, miembro_id, nombre, telefono)
select '00000000-0000-0000-0000-0000000000a0', ('00000000-0000-0000-0000-0000000a000' || n)::uuid, 'Contacto', '88888888'
from unnest(array['1', '2']) n;
insert into public.consentimientos (gym_id, miembro_id, tipo, version_documento)
select '00000000-0000-0000-0000-0000000000a0', ('00000000-0000-0000-0000-0000000a000' || n)::uuid, 'descargo',
       privado.version_vigente('descargo')
from unnest(array['1', '2']) n;

insert into public.tipos_clase (id, gym_id, nombre) values
  ('00000000-0000-0000-0000-00000000a0c1', '00000000-0000-0000-0000-0000000000a0', 'CrossFit');
insert into public.planes (id, gym_id, nombre, precio, tipo_limite, vigencia, vigencia_unidad) values
  ('00000000-0000-0000-0000-00000000a0d1', '00000000-0000-0000-0000-0000000000a0', 'Mensual', 30000, 'ilimitado', 30, 'dias');
insert into public.membresias (gym_id, miembro_id, plan_id, inicio)
select '00000000-0000-0000-0000-0000000000a0', ('00000000-0000-0000-0000-0000000a000' || n)::uuid,
       '00000000-0000-0000-0000-00000000a0d1', privado.hoy('00000000-0000-0000-0000-0000000000a0') - 1
from unnest(array['1', '2']) n;

-- s1 empieza en 3 horas, con cupo de 2; s2 empezó hace 30 minutos; s3 ya terminó.
insert into public.sesiones (id, gym_id, tipo_clase_id, fecha_local, inicia_en, termina_en, cupo)
select ('00000000-0000-0000-0000-00000000a0e' || x.n)::uuid, '00000000-0000-0000-0000-0000000000a0',
       '00000000-0000-0000-0000-00000000a0c1', ((now() + x.empieza) at time zone 'America/Costa_Rica')::date,
       now() + x.empieza, now() + x.empieza + interval '1 hour', x.cupo
from (values ('1', interval '3 hours', 2), ('2', interval '-30 minutes', 10), ('3', interval '-3 hours', 10)) as x(n, empieza, cupo);

create temporary table invitado (nombre text, id uuid);
grant select, insert on invitado to authenticated;

set local role anon;
select throws_ok($$ select * from public.invitados $$, '42501', null, 'sin sesión no se leen');

-- Ni el atleta ni el coach de otro gym agregan invitados.
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select throws_ok(
  $$ select public.agregar_invitado('00000000-0000-0000-0000-00000000a0e1', 'Laura', '8888-1111', '') $$,
  'P0001', 'Solo el staff del gym agrega invitados', 'el atleta no agrega invitados'
);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000b098","role":"authenticated"}', true);
select throws_ok(
  $$ select public.agregar_invitado('00000000-0000-0000-0000-00000000a0e1', 'Laura', '8888-1111', '') $$,
  'P0001', 'Solo el staff del gym agrega invitados', 'el coach de otro gym tampoco'
);

-- El coach agrega a Laura.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a098","role":"authenticated"}', true);
select lives_ok(
  $$ insert into invitado select 'Laura', public.agregar_invitado('00000000-0000-0000-0000-00000000a0e1',
       '  Laura Mora ', '8888-1111', 'Viene por Instagram') $$,
  'el coach agrega un invitado'
);
select is((select nombre from public.invitados), 'Laura Mora', 'el nombre se guarda sin espacios de más');

-- El atleta no ve a los invitados, pero sí que el lugar está ocupado.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select is((select count(*) from public.invitados)::int, 0, 'el atleta no ve a los invitados');
select is(
  (select ocupados from public.cupos_sesiones('00000000-0000-0000-0000-0000000000a0',
     privado.hoy('00000000-0000-0000-0000-0000000000a0') - 1, privado.hoy('00000000-0000-0000-0000-0000000000a0') + 1)
   where sesion_id = '00000000-0000-0000-0000-00000000a0e1'),
  1, 'el invitado ocupa un lugar del cupo'
);

-- Ana toma el último lugar; Fito queda en la lista de espera.
select lives_ok($$ select public.reservar_clase('00000000-0000-0000-0000-00000000a0e1') $$, 'Ana reserva el último lugar');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a002","role":"authenticated"}', true);
select throws_ok(
  $$ select public.reservar_clase('00000000-0000-0000-0000-00000000a0e1') $$,
  'P0001', 'La clase está llena', 'con el invitado y Ana, la clase está llena'
);
select lives_ok($$ select public.unirse_lista_espera('00000000-0000-0000-0000-00000000a0e1') $$, 'Fito se une a la lista de espera');

-- Llena, el staff tampoco agrega otro invitado.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a099","role":"authenticated"}', true);
select throws_ok(
  $$ select public.agregar_invitado('00000000-0000-0000-0000-00000000a0e1', 'Otro', '', '') $$,
  'P0001', 'La clase está llena', 'en una clase llena no entra otro invitado'
);

-- El admin quita a Laura: Fito sube de la lista.
select lives_ok($$ select public.quitar_invitado((select id from invitado where nombre = 'Laura')) $$, 'el admin quita al invitado');
select is(
  (select estado from public.reservas where miembro_id = '00000000-0000-0000-0000-0000000a0002'),
  'reservada', 'al quitar al invitado, Fito sube de la lista de espera'
);

-- El pase de lista del invitado.
select throws_ok(
  $$ select public.agregar_invitado('00000000-0000-0000-0000-00000000a0e3', 'Tarde', '', '') $$,
  'P0001', 'La clase ya terminó', 'no se agrega a una clase que ya terminó'
);
insert into invitado select 'Rosa', public.agregar_invitado('00000000-0000-0000-0000-00000000a0e2', 'Rosa', '', '');
select is(public.marcar_invitado((select id from invitado where nombre = 'Rosa'), true), 'asistio',
  'el staff marca que el invitado vino');

select is(
  (select string_agg(accion, ',' order by id) from public.auditoria where tabla = 'invitados'),
  'agregar_invitado,quitar_invitado,agregar_invitado,marcar_invitado',
  'agregar, quitar y marcar quedan en la auditoría'
);

select * from finish();
rollback;
