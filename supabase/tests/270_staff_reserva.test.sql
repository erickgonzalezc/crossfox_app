-- El staff entrena sin plan: un coach o un admin reserva sin membresía, pero
-- con el perfil completo y las demás reglas.
begin;
create extension if not exists pgtap with schema extensions;

select plan(7);

insert into auth.users (id, email)
select ('00000000-0000-0000-0000-00000000a0' || n)::uuid, 'u' || n || '@a.test'
from unnest(array['01','02','03','04']) as n;

insert into public.gyms (id, nombre, slug) values ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre)
select ('00000000-0000-0000-0000-0000000a00' || x.n)::uuid, '00000000-0000-0000-0000-0000000000a0',
       ('00000000-0000-0000-0000-00000000a0' || x.n)::uuid, x.roles::text[], 'activo', x.nombre
from (values
  ('01', '{coach,atleta}', 'Coach'),        -- sin plan, perfil completo
  ('02', '{admin}', 'Admin'),               -- sin plan, perfil incompleto
  ('03', '{coach}', 'Coach paquete'),       -- con un paquete: no se descuenta
  ('04', '{atleta}', 'Ana')                 -- atleta sin plan
) as x(n, roles, nombre);

-- Perfil completo para todos menos el admin.
insert into public.fichas_salud (miembro_id, gym_id)
select id, gym_id from public.miembros where nombre <> 'Admin';
insert into public.contactos_emergencia (gym_id, miembro_id, nombre, telefono)
select gym_id, id, 'Contacto', '88888888' from public.miembros where nombre <> 'Admin';
insert into public.consentimientos (gym_id, miembro_id, tipo, version_documento)
select gym_id, id, 'descargo', privado.version_vigente('descargo') from public.miembros where nombre <> 'Admin';

insert into public.tipos_clase (id, gym_id, nombre) values
  ('00000000-0000-0000-0000-00000000a0c1', '00000000-0000-0000-0000-0000000000a0', 'CrossFit');
insert into public.planes (id, gym_id, nombre, precio, tipo_limite, clases_paquete, vigencia, vigencia_unidad) values
  ('00000000-0000-0000-0000-00000000a0d3', '00000000-0000-0000-0000-0000000000a0', 'Diez', 30000, 'paquete', 10, 30, 'dias');
insert into public.membresias (gym_id, miembro_id, plan_id, inicio) values
  ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0003', '00000000-0000-0000-0000-00000000a0d3',
   privado.hoy('00000000-0000-0000-0000-0000000000a0') - 1);

create temporary table d as select privado.ultimo_dia_reservable('00000000-0000-0000-0000-0000000000a0') as d;

-- s1 y s2 caen el último día reservable; s3 el día anterior.
insert into public.sesiones (id, gym_id, tipo_clase_id, fecha_local, inicia_en, termina_en, cupo)
select ('00000000-0000-0000-0000-00000000a0e' || x.n)::uuid, '00000000-0000-0000-0000-0000000000a0',
       '00000000-0000-0000-0000-00000000a0c1', d.d + x.dia, now() + x.empieza, now() + x.empieza + interval '1 hour', 10
from d, (values ('1', 0, interval '1 day'), ('2', 0, interval '1 day 2 hours'), ('3', -1, interval '1 day')) as x(n, dia, empieza);

set local role authenticated;

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
create temporary table r_coach as select public.reservar_clase('00000000-0000-0000-0000-00000000a0e1') as id;
select is(
  (select estado || ' ' || (membresia_id is null) || ' ' || desconto_clase from public.reservas where id = (select id from r_coach)),
  'reservada true false',
  'el coach reserva sin plan, y la reserva queda sin membresía'
);
select throws_ok($$ select public.reservar_clase('00000000-0000-0000-0000-00000000a0e2') $$,
  'P0001', 'Ya tienes una clase ese día', 'el staff respeta una clase por día');
select lives_ok($$ select public.cancelar_reserva((select id from r_coach)) $$, 'y cancela su reserva');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a002","role":"authenticated"}', true);
select throws_ok($$ select public.reservar_clase('00000000-0000-0000-0000-00000000a0e1') $$,
  'P0001', 'Falta completar el perfil', 'el staff necesita el perfil completo');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a003","role":"authenticated"}', true);
select lives_ok($$ select public.reservar_clase('00000000-0000-0000-0000-00000000a0e3') $$,
  'un coach con paquete reserva');
reset role;
select is(
  (select clases_restantes from public.membresias where miembro_id = '00000000-0000-0000-0000-0000000a0003'),
  10, 'y no se le descuenta la clase'
);
set local role authenticated;

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a004","role":"authenticated"}', true);
select throws_ok($$ select public.reservar_clase('00000000-0000-0000-0000-00000000a0e1') $$,
  'P0001', 'No hay una membresía vigente para ese día', 'un atleta sin plan sigue sin poder reservar');

select * from finish();
rollback;
