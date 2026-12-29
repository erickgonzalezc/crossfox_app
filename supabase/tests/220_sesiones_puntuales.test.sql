-- F3-03: modificar, cancelar y reactivar una sesión puntual, crear una sesión
-- especial, y que el horario no pise lo que se cambió a mano.
begin;
create extension if not exists pgtap with schema extensions;

select plan(22);

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-00000000a001', 'atleta@a.test'),
  ('00000000-0000-0000-0000-00000000a007', 'coach2@a.test'),
  ('00000000-0000-0000-0000-00000000a008', 'coach@a.test'),
  ('00000000-0000-0000-0000-00000000a009', 'admin@a.test'),
  ('00000000-0000-0000-0000-00000000b009', 'admin@b.test');

insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre) values
  ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a001', '{atleta}', 'activo', 'Atleta'),
  ('00000000-0000-0000-0000-0000000a0007', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a007', '{coach}', 'activo', 'Coach Dos'),
  ('00000000-0000-0000-0000-0000000a0008', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a008', '{coach}', 'activo', 'Coach'),
  ('00000000-0000-0000-0000-0000000a0009', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a009', '{admin}', 'activo', 'Admin'),
  ('00000000-0000-0000-0000-0000000b0009', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b009', '{admin}', 'activo', 'Admin B');

insert into public.tipos_clase (id, gym_id, nombre, activo) values
  ('00000000-0000-0000-0000-00000000a0c1', '00000000-0000-0000-0000-0000000000a0', 'CrossFit', true),
  ('00000000-0000-0000-0000-00000000a0c2', '00000000-0000-0000-0000-0000000000a0', 'Halterofilia', true),
  ('00000000-0000-0000-0000-00000000a0c3', '00000000-0000-0000-0000-0000000000a0', 'Viejo', false);

create temporary table dia as
  select privado.hoy('00000000-0000-0000-0000-0000000000a0') as hoy,
         extract(isodow from privado.hoy('00000000-0000-0000-0000-0000000000a0') + 1)::smallint as manana;
grant select on dia to authenticated;

-- Mañana a las 6:00 con Coach: dos sesiones en la ventana (mañana y en 8 días).
insert into public.plantillas_clase (id, gym_id, tipo_clase_id, coach_id, dia_semana, hora_inicio, cupo)
select '00000000-0000-0000-0000-00000000a0a1', '00000000-0000-0000-0000-0000000000a0',
       '00000000-0000-0000-0000-00000000a0c1', '00000000-0000-0000-0000-0000000a0008', manana, '06:00', 15
from dia;

create temporary table s as
  select (select id from public.sesiones order by inicia_en limit 1) as primera;
grant select on s to authenticated;

-- Una sesión que ya pasó, para probar que no se cambia.
insert into public.sesiones (id, gym_id, tipo_clase_id, fecha_local, inicia_en, termina_en, cupo) values
  ('00000000-0000-0000-0000-00000000a0e9', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0c1',
   current_date - 1, now() - interval '1 day', now() - interval '23 hours', 10);

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a009","role":"authenticated"}', true);

-- ---------------------------------------------------------------------------
-- Modificar
-- ---------------------------------------------------------------------------

select lives_ok(
  $$ select public.modificar_sesion((select primera from s), '07:30', 90, '00000000-0000-0000-0000-00000000a0c2', 10,
       '00000000-0000-0000-0000-0000000a0007') $$,
  'el admin cambia hora, duración, tipo, cupo y coach de una sesión'
);
select is(
  (select to_char(inicia_en at time zone 'America/Costa_Rica', 'HH24:MI') || '-' ||
          to_char(termina_en at time zone 'America/Costa_Rica', 'HH24:MI') || ' cupo ' || cupo || ' ' || modificada
   from public.sesiones where id = (select primera from s)),
  '07:30-09:00 cupo 10 true',
  'la sesión queda con los cambios y marcada como modificada'
);
select is(
  (select fecha_local from public.sesiones where id = (select primera from s)),
  (select hoy + 1 from dia),
  'sigue en el mismo día'
);
select throws_ok(
  $$ select public.modificar_sesion((select primera from s), '07:30', 60, '00000000-0000-0000-0000-00000000a0c1', 10,
       '00000000-0000-0000-0000-0000000a0001') $$,
  '22023', null,
  'un atleta no puede ser el coach'
);
select throws_ok(
  $$ select public.modificar_sesion((select primera from s), '07:30', 60, '00000000-0000-0000-0000-00000000a0c3', 10) $$,
  '22023', null,
  'no se cambia a un tipo de clase desactivado'
);
select throws_ok(
  $$ select public.modificar_sesion((select primera from s), '07:30', 60, '00000000-0000-0000-0000-00000000a0c1', 0) $$,
  '22023', null,
  'el cupo es de 1 a 100'
);
select throws_ok(
  $$ select public.modificar_sesion('00000000-0000-0000-0000-00000000a0e9', '07:30', 60, '00000000-0000-0000-0000-00000000a0c1', 10) $$,
  '22023', null,
  'una sesión que ya empezó no se cambia'
);

-- ---------------------------------------------------------------------------
-- El horario no pisa lo que se cambió a mano
-- ---------------------------------------------------------------------------

update public.plantillas_clase set cupo = 20 where id = '00000000-0000-0000-0000-00000000a0a1';
select is(
  (select cupo from public.sesiones where id = (select primera from s)),
  10::smallint,
  'cambiar la plantilla no deshace el cambio puntual'
);
select is(
  (select count(*) from public.sesiones where plantilla_id = '00000000-0000-0000-0000-00000000a0a1'
     and fecha_local = (select hoy + 1 from dia)),
  1::bigint,
  'ni crea otra sesión para esa fecha'
);
select is(
  (select cupo from public.sesiones where plantilla_id = '00000000-0000-0000-0000-00000000a0a1'
     and fecha_local = (select hoy + 8 from dia)),
  20::smallint,
  'las demás fechas sí siguen a la plantilla'
);

-- ---------------------------------------------------------------------------
-- Cancelar y reactivar
-- ---------------------------------------------------------------------------

select throws_ok(
  $$ select public.cancelar_sesion((select id from public.sesiones where fecha_local = (select hoy + 8 from dia)), 'x') $$,
  '22023', null,
  'cancelar pide un motivo'
);

create temporary table segunda_actual as
  select id from public.sesiones where plantilla_id = '00000000-0000-0000-0000-00000000a0a1'
    and fecha_local = (select hoy + 8 from dia);

select lives_ok(
  $$ select public.cancelar_sesion((select id from segunda_actual), 'Feriado') $$,
  'el admin cancela una sesión con motivo'
);
select is(
  (select estado || ': ' || motivo_cancelacion from public.sesiones where id = (select id from segunda_actual)),
  'cancelada: Feriado',
  'la sesión queda cancelada con su motivo'
);
select lives_ok(
  $$ select public.cancelar_sesion((select id from segunda_actual), 'Otra vez') $$,
  'cancelar dos veces no da error'
);
select is(
  (select motivo_cancelacion from public.sesiones where id = (select id from segunda_actual)),
  'Feriado',
  'y deja el primer motivo'
);

update public.plantillas_clase set duracion_min = 45 where id = '00000000-0000-0000-0000-00000000a0a1';
select is(
  (select estado from public.sesiones where id = (select id from segunda_actual)),
  'cancelada',
  'cambiar la plantilla no revive una sesión cancelada'
);

select lives_ok(
  $$ select public.reactivar_sesion((select id from segunda_actual)) $$,
  'el admin reactiva una sesión cancelada'
);
select is(
  (select estado || coalesce(motivo_cancelacion, '') from public.sesiones where id = (select id from segunda_actual)),
  'programada',
  'vuelve a estar programada, sin motivo'
);

-- ---------------------------------------------------------------------------
-- Sesión puntual
-- ---------------------------------------------------------------------------

create temporary table especial as
  select public.crear_sesion('00000000-0000-0000-0000-0000000000a0', (select hoy + 3 from dia), '10:00', 120,
    '00000000-0000-0000-0000-00000000a0c1', 30) as id;
select is(
  (select count(*) from public.sesiones where id = (select id from especial) and plantilla_id is null and cupo = 30),
  1::bigint,
  'el admin crea una clase especial sin plantilla'
);

-- ---------------------------------------------------------------------------
-- Quién puede
-- ---------------------------------------------------------------------------

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a008","role":"authenticated"}', true);
select lives_ok(
  $$ select public.cambiar_coach_sesion((select id from segunda_actual), '00000000-0000-0000-0000-0000000a0008') $$,
  'el coach puede cubrir una clase'
);
select throws_ok(
  $$ select public.cancelar_sesion((select id from segunda_actual), 'No vengo') $$,
  '42501', null,
  'pero no cancelarla'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000b009","role":"authenticated"}', true);
select throws_ok(
  $$ select public.cancelar_sesion((select id from segunda_actual), 'Ajena') $$,
  '42501', null,
  'el admin de otro gym no toca estas sesiones'
);

select * from finish();
rollback;
