-- F5-02: las reservas sin asistencia se cierran solas.
-- F5-12: si nadie pasó lista en la clase, quedan como asistió y sin
-- penalización; si el staff marcó a alguien, las sin marcar son no-show.
begin;
create extension if not exists pgtap with schema extensions;

select plan(19);

insert into auth.users (id, email)
select ('00000000-0000-0000-0000-00000000a0' || n)::uuid, 'u' || n || '@a.test'
from unnest(array['01','02','03','04','05','06','98']) as n;
insert into auth.users (id, email) values ('00000000-0000-0000-0000-00000000b001', 'atleta@b.test');

insert into public.gyms (id, nombre, slug, configuracion) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a', '{}'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b', '{"no_show_auto_horas": 6}');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre)
select ('00000000-0000-0000-0000-0000000a00' || x.n)::uuid, '00000000-0000-0000-0000-0000000000a0',
       ('00000000-0000-0000-0000-00000000a0' || x.n)::uuid, x.roles::text[], 'activo', x.nombre
from (values ('01', '{atleta}', 'Ana'), ('02', '{atleta}', 'Fito'), ('03', '{atleta}', 'Leo'),
             ('04', '{atleta}', 'Mia'), ('05', '{atleta}', 'Nora'), ('06', '{atleta}', 'Teo'),
             ('98', '{coach}', 'Coach')) as x(n, roles, nombre);
insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre) values
  ('00000000-0000-0000-0000-0000000b0001', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b001', '{atleta}', 'activo', 'Beto');

insert into public.tipos_clase (id, gym_id, nombre) values
  ('00000000-0000-0000-0000-00000000a0c1', '00000000-0000-0000-0000-0000000000a0', 'CrossFit'),
  ('00000000-0000-0000-0000-00000000b0c1', '00000000-0000-0000-0000-0000000000b0', 'CrossFit');

-- s1 empezó hace 3 horas, s2 hace 1 hora, s3 hace 3 días, s4 hace 3 horas pero
-- se canceló; s5 es del gym B (6 horas de plazo) y empezó hace 4 horas; s6
-- empezó hace 3 horas y nadie pasó lista.
insert into public.sesiones (id, gym_id, tipo_clase_id, fecha_local, inicia_en, termina_en, cupo, estado, motivo_cancelacion, cancelada_en)
select ('00000000-0000-0000-0000-00000000' || x.g || '0e' || x.n)::uuid,
       ('00000000-0000-0000-0000-0000000000' || x.g || '0')::uuid,
       ('00000000-0000-0000-0000-00000000' || x.g || '0c1')::uuid,
       ((now() + x.empieza) at time zone 'America/Costa_Rica')::date,
       now() + x.empieza, now() + x.empieza + interval '1 hour', 10, x.estado,
       case when x.estado = 'cancelada' then 'Lluvia' end, case when x.estado = 'cancelada' then now() end
from (values ('a', '1', interval '-3 hours', 'programada'), ('a', '2', interval '-1 hour', 'programada'),
             ('a', '3', interval '-3 days', 'programada'), ('a', '4', interval '-3 hours', 'cancelada'),
             ('b', '5', interval '-4 hours', 'programada'), ('a', '6', interval '-3 hours', 'programada')) as x(g, n, empieza, estado);

-- Reservas: rNM = sesión N, miembro M (una activa por miembro y día).
-- En s1 el coach ya marcó a Fito: empezó a pasar lista.
insert into public.reservas (id, gym_id, sesion_id, miembro_id, fecha_local, estado, cancelada_en, asistencia_marcada_por)
select ('00000000-0000-0000-0000-0000000f00' || x.s || x.m)::uuid, s.gym_id, s.id,
       ('00000000-0000-0000-0000-0000000' || x.g || '000' || x.m)::uuid, s.fecha_local, x.estado,
       case when x.estado = 'cancelada' then now() end,
       case when x.estado = 'asistio' then '00000000-0000-0000-0000-0000000a0098'::uuid end
from (values ('a', '1', '1', 'reservada'), ('a', '1', '2', 'asistio'), ('a', '1', '3', 'cancelada'),
             ('a', '2', '3', 'reservada'), ('a', '3', '1', 'reservada'), ('a', '4', '4', 'reservada'),
             ('b', '5', '1', 'reservada'), ('a', '6', '5', 'reservada'), ('a', '6', '6', 'reservada')) as x(g, s, m, estado)
join public.sesiones s on s.id = ('00000000-0000-0000-0000-00000000' || x.g || '0e' || x.s)::uuid;

select is(
  (select schedule from cron.job where jobname = 'marcar-no-shows'),
  '*/15 * * * *',
  'la tarea corre cada 15 minutos'
);

select is(privado.marcar_no_shows(), 3, 'la tarea cierra tres reservas');
select is(
  (select estado || '|' || coalesce(asistencia_marcada_por::text, 'auto') from public.reservas where id = '00000000-0000-0000-0000-0000000f0011'),
  'no_show|auto',
  'Ana, sin marcar en una clase donde el coach pasó lista, queda como no-show automático'
);
select is(
  (select count(*) from public.penalizaciones p join public.sesiones s on s.id = '00000000-0000-0000-0000-00000000a0e1'
   where p.reserva_id = '00000000-0000-0000-0000-0000000f0011' and p.fecha = s.fecha_local)::int,
  1, 'y queda penalizada el día de la clase'
);
select is((select estado from public.reservas where id = '00000000-0000-0000-0000-0000000f0012'), 'asistio',
  'quien ya estaba marcado no cambia');
select is(
  (select string_agg(estado || '|' || coalesce(asistencia_marcada_por::text, 'auto'), ',' order by id)
   from public.reservas where sesion_id = '00000000-0000-0000-0000-00000000a0e6'),
  'asistio|auto,asistio|auto',
  'en una clase sin pase de lista, Nora y Teo quedan como asistió automático'
);
select is(
  (select count(*) from public.penalizaciones
   where reserva_id in ('00000000-0000-0000-0000-0000000f0065', '00000000-0000-0000-0000-0000000f0066'))::int,
  0, 'y nadie queda penalizado por un pase de lista que no se hizo'
);
select is((select estado from public.reservas where id = '00000000-0000-0000-0000-0000000f0013'), 'cancelada',
  'una reserva cancelada no cambia');
select is((select estado from public.reservas where id = '00000000-0000-0000-0000-0000000f0023'), 'reservada',
  'una clase que empezó hace 1 hora todavía espera el pase de lista');
select is((select estado from public.reservas where id = '00000000-0000-0000-0000-0000000f0031'), 'reservada',
  'una clase de hace más de 2 días no se toca');
select is((select estado from public.reservas where id = '00000000-0000-0000-0000-0000000f0044'), 'reservada',
  'una clase cancelada no da no-show');
select is((select estado from public.reservas where id = '00000000-0000-0000-0000-0000000f0051'), 'reservada',
  'el gym B, con 6 horas de plazo, todavía espera');

select is(privado.marcar_no_shows(), 0, 'correrla otra vez no cambia nada');

update public.gyms set configuracion = '{"no_show_auto_horas": 3}' where id = '00000000-0000-0000-0000-0000000000b0';
select is(privado.marcar_no_shows(), 1, 'con 3 horas de plazo, el gym B cierra la suya');
select is((select estado from public.reservas where id = '00000000-0000-0000-0000-0000000f0051'), 'asistio',
  'Beto, solo en una clase sin pase de lista, queda como asistió');
select is((select count(*) from public.penalizaciones where gym_id = '00000000-0000-0000-0000-0000000000b0')::int, 0,
  'sin penalización en el gym B');

select throws_ok(
  $$ update public.gyms set configuracion = '{"no_show_auto_horas": 0}' where id = '00000000-0000-0000-0000-0000000000a0' $$,
  '23514', null, 'el plazo es de 1 a 24 horas'
);

-- El coach corrige el no-show automático y el asistió automático; nadie más corre la tarea.
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a098","role":"authenticated"}', true);
select is(public.marcar_asistencia('00000000-0000-0000-0000-0000000f0011', true), 'asistio',
  'el coach corrige el no-show automático y la penalización se quita');
select is(public.marcar_asistencia('00000000-0000-0000-0000-0000000f0065', false), 'no_show',
  'y puede marcar que Nora en realidad no vino');
select throws_ok($$ select privado.marcar_no_shows() $$, '42501', null, 'un usuario no corre la tarea');

select * from finish();
rollback;
