-- F7-10: meta mensual y racha de semanas. F7-11: notas privadas del coach.
begin;
create extension if not exists pgtap with schema extensions;

select plan(21);

insert into auth.users (id, email)
select ('00000000-0000-0000-0000-00000000' || n)::uuid, n || '@a.test'
from unnest(array['a001', 'a002', 'a097', 'a098', 'a099', 'b001']) as n;

insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre) values
  ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a001', '{atleta}', 'activo', 'Ana'),
  ('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a002', '{atleta}', 'activo', 'Leo'),
  ('00000000-0000-0000-0000-0000000a0097', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a097', '{coach}', 'activo', 'Coach 2'),
  ('00000000-0000-0000-0000-0000000a0098', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a098', '{coach}', 'activo', 'Coach'),
  ('00000000-0000-0000-0000-0000000a0099', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a099', '{admin}', 'activo', 'Admin'),
  ('00000000-0000-0000-0000-0000000b0001', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b001', '{atleta}', 'activo', 'Beto');

insert into public.tipos_clase (id, gym_id, nombre) values
  ('00000000-0000-0000-0000-00000000a0c1', '00000000-0000-0000-0000-0000000000a0', 'CrossFit');

-- Las fechas de asistencia, contadas desde el lunes de esta semana (en la hora del gym).
create temporary table asistencias (miembro uuid, fecha date);
insert into asistencias
select '00000000-0000-0000-0000-0000000a0001'::uuid, f.lunes + x.dias
from (select date_trunc('week', privado.hoy('00000000-0000-0000-0000-0000000000a0'))::date as lunes) f,
     -- Ana: las 3 semanas pasadas (racha 3, no vino esta semana todavía), un hueco
     -- y antes 4 semanas seguidas (mejor racha 4).
     (values (-7), (-12), (-19), (-35), (-42), (-47), (-56)) as x(dias)
union all
-- Leo: solo esta semana.
select '00000000-0000-0000-0000-0000000a0002'::uuid, date_trunc('week', privado.hoy('00000000-0000-0000-0000-0000000000a0'))::date;

insert into public.sesiones (id, gym_id, tipo_clase_id, fecha_local, inicia_en, termina_en, cupo, estado)
select gen_random_uuid(), '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0c1',
       d.fecha, (d.fecha + time '06:00') at time zone 'America/Costa_Rica',
       (d.fecha + time '07:00') at time zone 'America/Costa_Rica', 10, 'programada'
from (select distinct fecha from asistencias) d;

insert into public.reservas (gym_id, sesion_id, miembro_id, fecha_local, estado)
select s.gym_id, s.id, a.miembro, a.fecha, 'asistio'
from asistencias a join public.sesiones s on s.fecha_local = a.fecha;

-- Las de Ana que caen en este mes.
create temporary table esperado as
select count(*)::int as mes from asistencias
where miembro = '00000000-0000-0000-0000-0000000a0001'
  and fecha >= date_trunc('month', privado.hoy('00000000-0000-0000-0000-0000000000a0'))::date;
grant select on esperado to authenticated;

set local role anon;
select throws_ok($$ select * from public.notas_coach $$, '42501', null, 'sin sesión no se leen las notas');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);

-- F7-10: la meta y la constancia de Ana.
select lives_ok($$ select public.fijar_meta('00000000-0000-0000-0000-0000000000a0', 12) $$, 'Ana fija su meta');
select is((select clases_mes from public.metas), 12, 'la meta queda guardada');
select throws_ok(
  $$ select public.fijar_meta('00000000-0000-0000-0000-0000000000a0', 40) $$,
  'P0001', 'La meta va de 1 a 31 clases al mes', 'una meta de 40 clases no vale'
);
select throws_ok(
  $$ insert into public.metas (miembro_id, gym_id, clases_mes) values ('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-0000000000a0', 5) $$,
  '42501', null, 'nadie escribe la tabla de metas directo'
);
select is(
  (select (c ->> 'racha_semanas')::int from (select public.mi_constancia('00000000-0000-0000-0000-0000000000a0') c) x),
  3, 'la racha de Ana son las 3 semanas pasadas: esta semana no la rompe'
);
select is(
  (select (c ->> 'mejor_racha')::int from (select public.mi_constancia('00000000-0000-0000-0000-0000000000a0') c) x),
  4, 'su mejor racha fueron 4 semanas'
);
select is(
  (select row((c ->> 'clases_mes')::int, (c ->> 'meta')::int, (c ->> 'vino_esta_semana')::boolean)::text
   from (select public.mi_constancia('00000000-0000-0000-0000-0000000000a0') c) x),
  row((select mes from esperado), 12, false)::text,
  'cuenta las clases del mes, trae la meta y que esta semana todavía no vino'
);
select throws_ok(
  $$ select public.mi_constancia('00000000-0000-0000-0000-0000000000b0') $$,
  'P0001', 'No eres miembro de este gym', 'no se pide la constancia de otro gym'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a002","role":"authenticated"}', true);
select is(
  (select row((c ->> 'racha_semanas')::int, (c ->> 'vino_esta_semana')::boolean, c ->> 'meta')::text
   from (select public.mi_constancia('00000000-0000-0000-0000-0000000000a0') c) x),
  row(1, true, null::text)::text,
  'Leo vino esta semana: racha de 1, sin meta'
);
select is((select count(*) from public.metas), 0::bigint, 'Leo no ve la meta de Ana');

-- F7-11: notas del coach.
select throws_ok(
  $$ select public.guardar_nota_coach('00000000-0000-0000-0000-0000000a0001', 'Hola') $$,
  'P0001', 'Solo coach y admin escriben notas', 'un atleta no escribe notas'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a098","role":"authenticated"}', true);
create temporary table nota (id uuid);
grant select, insert on nota to authenticated;
select lives_ok(
  $$ insert into nota select public.guardar_nota_coach('00000000-0000-0000-0000-0000000a0001', '  Cuidar la rodilla izquierda  ') $$,
  'el coach escribe una nota sobre Ana'
);
select is(
  (select row(cuerpo, autor_id)::text from public.notas_coach),
  row('Cuidar la rodilla izquierda', '00000000-0000-0000-0000-0000000a0098'::uuid)::text,
  'la nota queda con su autor y sin espacios de más'
);
select is((select clases_mes from public.metas), 12, 'el coach ve la meta de Ana');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a097","role":"authenticated"}', true);
select is((select count(*) from public.notas_coach), 1::bigint, 'otro coach también la lee');
select throws_ok(
  $$ select public.borrar_nota_coach((select id from nota)) $$,
  'P0001', 'Solo quien la escribió o el admin la borra', 'pero no la borra'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a099","role":"authenticated"}', true);
select lives_ok(
  $$ select public.guardar_nota_coach('00000000-0000-0000-0000-0000000a0001', 'Rodilla: ya mejor', (select id from nota)) $$,
  'el admin corrige la nota'
);

-- El atleta no ve las notas sobre él.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select is((select count(*) from public.notas_coach), 0::bigint, 'Ana no ve las notas sobre ella');
select is(
  (select (d ->> 'meta_clases_mes')::int from (select public.exportar_mis_datos('00000000-0000-0000-0000-0000000000a0') d) x),
  12, 'su meta va en "descargar mis datos"'
);

-- Al aprobar la eliminación de Ana se van su meta y las notas sobre ella.
select public.pedir_eliminacion('00000000-0000-0000-0000-0000000000a0');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a099","role":"authenticated"}', true);
select public.resolver_eliminacion((select id from public.solicitudes_datos where tipo = 'eliminar'), true);
select is(
  (select row((select count(*) from public.notas_coach), (select count(*) from public.metas))::text),
  row(0::bigint, 0::bigint)::text,
  'al aprobar la eliminación se borran su meta y las notas sobre ella'
);

select * from finish();
rollback;
