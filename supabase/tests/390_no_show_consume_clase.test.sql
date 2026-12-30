-- F5-05: con un plan de paquete, el no-show consume la clase. Criterio del
-- plan: el saldo baja al marcar no-show.
--
-- La clase se descuenta al reservar (F3-04) y solo vuelve si el atleta cancela
-- a tiempo (F3-05) o si se cancela la clase (F3-03). Esta prueba fija que
-- después de un no-show no vuelve: ni con el pase de lista, ni al corregir la
-- marca, ni al intentar cancelar. El cierre automático sin pase de lista deja
-- la reserva como asistió (F5-12), y la clase también queda usada. Así, al marcar
-- no-show el saldo queda una clase más bajo que antes de reservar.
--
-- La excepción es que el admin levante la penalización (decisión del dueño del
-- gym, 2026-12-29): se quita la reserva de la falta, la clase vuelve y el
-- atleta puede reservar otra, también el mismo día.
begin;
create extension if not exists pgtap with schema extensions;

select plan(20);

insert into auth.users (id, email)
select ('00000000-0000-0000-0000-00000000a0' || n)::uuid, 'u' || n || '@a.test'
from unnest(array['01','02','99']) as n;

insert into public.gyms (id, nombre, slug) values ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre)
select ('00000000-0000-0000-0000-0000000a00' || x.n)::uuid, '00000000-0000-0000-0000-0000000000a0',
       ('00000000-0000-0000-0000-00000000a0' || x.n)::uuid, x.roles::text[], 'activo', x.nombre
from (values ('01', '{atleta}', 'Ana'), ('02', '{atleta}', 'Fito'), ('99', '{admin}', 'Admin')) as x(n, roles, nombre);

-- Ana tiene el perfil completo para reservar.
insert into public.fichas_salud (miembro_id, gym_id) values
  ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0');
insert into public.contactos_emergencia (gym_id, miembro_id, nombre, telefono) values
  ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0001', 'Contacto', '88888888');
insert into public.consentimientos (gym_id, miembro_id, tipo, version_documento) values
  ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0001', 'descargo', privado.version_vigente('descargo'));

insert into public.tipos_clase (id, gym_id, nombre) values
  ('00000000-0000-0000-0000-00000000a0c1', '00000000-0000-0000-0000-0000000000a0', 'CrossFit');

insert into public.planes (id, gym_id, nombre, precio, tipo_limite, clases_por_semana, clases_paquete, vigencia, vigencia_unidad) values
  ('00000000-0000-0000-0000-00000000a0d3', '00000000-0000-0000-0000-0000000000a0', 'Diez', 30000, 'paquete', null, 10, 30, 'dias');

insert into public.membresias (gym_id, miembro_id, plan_id, inicio)
select '00000000-0000-0000-0000-0000000000a0', ('00000000-0000-0000-0000-0000000a00' || n)::uuid,
       '00000000-0000-0000-0000-00000000a0d3', privado.hoy('00000000-0000-0000-0000-0000000000a0') - 1
from unnest(array['01', '02']) as n;
-- Cada uno ya reservó su clase de hoy: le quedan 9 de 10.
update public.membresias set clases_restantes = 9;

-- s1 empezó hace 30 minutos (Ana), s2 hace 3 horas (Fito).
insert into public.sesiones (id, gym_id, tipo_clase_id, fecha_local, inicia_en, termina_en, cupo)
select ('00000000-0000-0000-0000-00000000a0e' || x.n)::uuid, '00000000-0000-0000-0000-0000000000a0',
       '00000000-0000-0000-0000-00000000a0c1', ((now() + x.empieza) at time zone 'America/Costa_Rica')::date,
       now() + x.empieza, now() + x.empieza + interval '1 hour', 10
from (values ('1', interval '-30 minutes'), ('2', interval '-3 hours')) as x(n, empieza);
-- s3 es otra clase del mismo día que s1, todavía abierta.
insert into public.sesiones (id, gym_id, tipo_clase_id, fecha_local, inicia_en, termina_en, cupo)
select '00000000-0000-0000-0000-00000000a0e3', gym_id, tipo_clase_id, fecha_local,
       now() + interval '1 hour', now() + interval '2 hours', 10
from public.sesiones where id = '00000000-0000-0000-0000-00000000a0e1';

insert into public.reservas (id, gym_id, sesion_id, miembro_id, membresia_id, fecha_local, estado, desconto_clase)
select ('00000000-0000-0000-0000-0000000f00' || x.s || x.m)::uuid, s.gym_id, s.id, m.miembro_id, m.id,
       s.fecha_local, 'reservada', true
from (values ('1', '1'), ('2', '2')) as x(s, m)
join public.sesiones s on s.id = ('00000000-0000-0000-0000-00000000a0e' || x.s)::uuid
join public.membresias m on m.miembro_id = ('00000000-0000-0000-0000-0000000a000' || x.m)::uuid;

create temp table saldo_de (nombre text, miembro uuid);
insert into saldo_de values ('Ana', '00000000-0000-0000-0000-0000000a0001'), ('Fito', '00000000-0000-0000-0000-0000000a0002');
grant select on saldo_de to authenticated;

-- El cierre automático (F5-02, F5-12): nadie pasó lista en la de hace 3
-- horas, así que Fito queda como asistió, y la clase igual queda usada.
select is(privado.marcar_no_shows(), 1, 'la tarea cierra la reserva de Fito');
select is((select estado from public.reservas where id = '00000000-0000-0000-0000-0000000f0022'), 'asistio',
  'sin pase de lista, Fito queda como asistió');
select is((select clases_restantes from public.membresias where miembro_id = '00000000-0000-0000-0000-0000000a0002'), 9,
  'a Fito no se le devuelve la clase: la usó');
select is((select desconto_clase from public.reservas where id = '00000000-0000-0000-0000-0000000f0022'), true,
  'la reserva sigue contando como clase usada');

-- El pase de lista (F5-01): Ana no vino. Lo pasa el admin, que además ve los
-- saldos (el coach no ve las membresías).
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a099","role":"authenticated"}', true);
select is(public.marcar_asistencia('00000000-0000-0000-0000-0000000f0011', false), 'no_show', 'el admin marca que Ana no vino');
select is((select clases_restantes from public.membresias where miembro_id = '00000000-0000-0000-0000-0000000a0001'), 9,
  'a Ana tampoco se le devuelve');

-- Corregir la marca no cambia el saldo: venir o no venir, la clase se usó.
select is(public.marcar_asistencia('00000000-0000-0000-0000-0000000f0011', true), 'asistio', 'el admin corrige: Ana sí vino');
select is(public.marcar_asistencia('00000000-0000-0000-0000-0000000f0011', false), 'no_show', 'y vuelve a marcar que no vino');
select is((select clases_restantes from public.membresias where miembro_id = '00000000-0000-0000-0000-0000000a0001'), 9,
  'corregir la marca no mueve el saldo');

-- Cancelar después del no-show no devuelve la clase.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select throws_ok(
  $$ select public.cancelar_reserva('00000000-0000-0000-0000-0000000f0011') $$,
  'P0001', 'Esta reserva ya no se puede cancelar', 'Ana no puede cancelar un no-show para recuperar la clase'
);
select is(
  (select m.clases_restantes from public.membresias m join saldo_de d on d.miembro = m.miembro_id where d.nombre = 'Ana'), 9,
  'Ana ve que le quedan 9 clases'
);

select throws_ok(
  $$ select public.reservar_clase('00000000-0000-0000-0000-00000000a0e3') $$,
  'P0001', 'Hoy no puedes reservar por una falta sin aviso', 'con la falta, Ana no puede reservar otra clase ese día'
);

-- Levantar la penalización (F5-04) quita la reserva de la falta y devuelve la clase.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a099","role":"authenticated"}', true);
select lives_ok(
  $$ select public.levantar_penalizacion(
       (select id from public.penalizaciones where reserva_id = '00000000-0000-0000-0000-0000000f0011'), 'Avisó tarde') $$,
  'el admin levanta la penalización de Ana'
);
select is((select estado || '|' || desconto_clase from public.reservas where id = '00000000-0000-0000-0000-0000000f0011'),
  'cancelada|false', 'la reserva de la falta se quita');
select is((select clases_restantes from public.membresias where miembro_id = '00000000-0000-0000-0000-0000000a0001'), 10,
  'y la clase vuelve al paquete');
select is(
  (select count(*) from public.penalizaciones where reserva_id = '00000000-0000-0000-0000-0000000f0011' and levantada_en is not null)::int,
  1, 'la penalización queda levantada en el historial'
);
select is((select count(*) from public.auditoria where accion = 'quitar_falta')::int, 1, 'quitar la falta queda en la auditoría');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select lives_ok($$ select public.reservar_clase('00000000-0000-0000-0000-00000000a0e3') $$,
  'Ana reserva otra clase el mismo día');
select is(
  (select m.clases_restantes from public.membresias m join saldo_de d on d.miembro = m.miembro_id where d.nombre = 'Ana'), 9,
  'la nueva reserva descuenta su clase'
);
reset role;

-- Si después se cancela la clase, solo se liberan las reservas sin marca.
select is(privado.liberar_reservas('00000000-0000-0000-0000-00000000a0e2'), 0,
  'cancelar la clase no toca una reserva ya cerrada ni devuelve su clase');

select * from finish();
rollback;
