-- F5-01 y F5-03: marcar_asistencia() y la penalización por no-show.
begin;
create extension if not exists pgtap with schema extensions;

select plan(16);

insert into auth.users (id, email)
select ('00000000-0000-0000-0000-00000000a0' || n)::uuid, 'u' || n || '@a.test'
from unnest(array['01','02','03','98','99']) as n;
insert into auth.users (id, email) values ('00000000-0000-0000-0000-00000000b099', 'admin@b.test');

insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre)
select ('00000000-0000-0000-0000-0000000a00' || x.n)::uuid, '00000000-0000-0000-0000-0000000000a0',
       ('00000000-0000-0000-0000-00000000a0' || x.n)::uuid, x.roles::text[], 'activo', x.nombre
from (values ('01', '{atleta}', 'Ana'), ('02', '{atleta}', 'Fito'), ('03', '{atleta}', 'Leo'),
             ('98', '{coach}', 'Coach'), ('99', '{admin}', 'Admin')) as x(n, roles, nombre);
insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre) values
  ('00000000-0000-0000-0000-0000000b0099', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b099', '{admin}', 'activo', 'Admin B');

insert into public.tipos_clase (id, gym_id, nombre) values
  ('00000000-0000-0000-0000-00000000a0c1', '00000000-0000-0000-0000-0000000000a0', 'CrossFit');

-- s1 empezó hace 30 minutos, s2 empieza en 2 horas, s3 fue hace 3 días.
insert into public.sesiones (id, gym_id, tipo_clase_id, fecha_local, inicia_en, termina_en, cupo)
select ('00000000-0000-0000-0000-00000000a0e' || x.n)::uuid, '00000000-0000-0000-0000-0000000000a0',
       '00000000-0000-0000-0000-00000000a0c1', ((now() + x.empieza) at time zone 'America/Costa_Rica')::date,
       now() + x.empieza, now() + x.empieza + interval '1 hour', 10
from (values ('1', interval '-30 minutes'), ('2', interval '2 hours'), ('3', interval '-3 days')) as x(n, empieza);

-- Reservas: rNM = sesión N, miembro M (una activa por miembro y día).
insert into public.reservas (id, gym_id, sesion_id, miembro_id, fecha_local, estado, cancelada_en)
select ('00000000-0000-0000-0000-0000000f00' || x.s || x.m)::uuid, s.gym_id, s.id,
       ('00000000-0000-0000-0000-0000000a000' || x.m)::uuid, s.fecha_local, x.estado,
       case when x.estado = 'cancelada' then now() end
from (values ('1', '1', 'reservada'), ('1', '2', 'reservada'), ('1', '3', 'cancelada'),
             ('2', '3', 'reservada'), ('3', '1', 'reservada')) as x(s, m, estado)
join public.sesiones s on s.id = ('00000000-0000-0000-0000-00000000a0e' || x.s)::uuid;

set local role authenticated;

-- Coach: pasa lista en la clase que empezó.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a098","role":"authenticated"}', true);
select is(public.marcar_asistencia('00000000-0000-0000-0000-0000000f0011', true), 'asistio', 'el coach marca que Ana asistió');
select is(public.marcar_asistencia('00000000-0000-0000-0000-0000000f0011', true), 'asistio', 'marcarlo otra vez no cambia nada');
select is(public.marcar_asistencia('00000000-0000-0000-0000-0000000f0012', false), 'no_show', 'y que Fito no vino');
select is(
  (select estado || '|' || asistencia_marcada_por::text from public.reservas where id = '00000000-0000-0000-0000-0000000f0012'),
  'no_show|00000000-0000-0000-0000-0000000a0098',
  'la reserva queda como no-show, marcada por el coach'
);
select is(
  (select count(*) from public.penalizaciones p join public.sesiones s on s.id = '00000000-0000-0000-0000-00000000a0e1'
   where p.reserva_id = '00000000-0000-0000-0000-0000000f0012' and p.fecha = s.fecha_local and p.levantada_en is null)::int,
  1, 'el no-show penaliza a Fito el día de la clase'
);

-- Corregir: Fito sí vino.
select is(public.marcar_asistencia('00000000-0000-0000-0000-0000000f0012', true), 'asistio', 'el coach corrige: Fito sí vino');
select is((select count(*) from public.penalizaciones where reserva_id = '00000000-0000-0000-0000-0000000f0012')::int, 0,
  'al corregir se quita la penalización');

select throws_ok(
  $$ select public.marcar_asistencia('00000000-0000-0000-0000-0000000f0013', true) $$,
  'P0001', 'Esta reserva no está en la clase', 'una reserva cancelada no se marca'
);
select throws_ok(
  $$ select public.marcar_asistencia('00000000-0000-0000-0000-0000000f0023', true) $$,
  'P0001', 'La lista se pasa desde 15 minutos antes de la clase', 'una clase que no ha empezado todavía no'
);
select throws_ok(
  $$ select public.marcar_asistencia('00000000-0000-0000-0000-0000000f0031', false) $$,
  'P0001', 'Ya pasaron más de 2 días desde la clase', 'una clase de hace 3 días ya no'
);

-- Atleta y admin de otro gym: no pasan lista.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select throws_ok(
  $$ select public.marcar_asistencia('00000000-0000-0000-0000-0000000f0011', false) $$,
  'P0001', 'Solo el staff del gym pasa lista', 'el atleta no pasa lista'
);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000b099","role":"authenticated"}', true);
select throws_ok(
  $$ select public.marcar_asistencia('00000000-0000-0000-0000-0000000f0011', false) $$,
  'P0001', 'Solo el staff del gym pasa lista', 'el admin de otro gym tampoco'
);

-- Admin: otro no-show, y una penalización ya levantada se queda al corregir.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a099","role":"authenticated"}', true);
select is(public.marcar_asistencia('00000000-0000-0000-0000-0000000f0012', false), 'no_show', 'el admin vuelve a marcar el no-show');
reset role;
update public.penalizaciones set levantada_en = now(), levantada_por = '00000000-0000-0000-0000-0000000a0099'
where reserva_id = '00000000-0000-0000-0000-0000000f0012';
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a099","role":"authenticated"}', true);
do $$ begin perform public.marcar_asistencia('00000000-0000-0000-0000-0000000f0012', true); end $$;
select is((select count(*) from public.penalizaciones where reserva_id = '00000000-0000-0000-0000-0000000f0012')::int, 1,
  'una penalización levantada queda en el historial aunque se corrija la marca');
select is(
  (select count(*) from public.auditoria where accion = 'corregir_asistencia')::int, 3,
  'cada corrección queda en la auditoría'
);

-- Fito ve su penalización.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a002","role":"authenticated"}', true);
select is((select count(*) from public.penalizaciones)::int, 1, 'el atleta ve su penalización');

select * from finish();
rollback;
