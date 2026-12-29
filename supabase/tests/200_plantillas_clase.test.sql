-- F3-01: plantillas semanales de clases. El admin crea y edita; todos los
-- miembros del gym leen; el coach tiene que ser staff activo.
begin;
create extension if not exists pgtap with schema extensions;

select plan(17);

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-00000000a001', 'atleta@a.test'),
  ('00000000-0000-0000-0000-00000000a008', 'coach@a.test'),
  ('00000000-0000-0000-0000-00000000a009', 'admin@a.test'),
  ('00000000-0000-0000-0000-00000000b009', 'admin@b.test');

insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre) values
  ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a001', '{atleta}', 'pendiente', 'Atleta'),
  ('00000000-0000-0000-0000-0000000a0008', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a008', '{coach}', 'activo', 'Coach'),
  ('00000000-0000-0000-0000-0000000a0009', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a009', '{admin}', 'activo', 'Admin'),
  ('00000000-0000-0000-0000-0000000b0009', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b009', '{admin}', 'activo', 'Admin B');

insert into public.tipos_clase (id, gym_id, nombre, activo) values
  ('00000000-0000-0000-0000-00000000a0c1', '00000000-0000-0000-0000-0000000000a0', 'CrossFit', true),
  ('00000000-0000-0000-0000-00000000a0c2', '00000000-0000-0000-0000-0000000000a0', 'Open Gym', true),
  ('00000000-0000-0000-0000-00000000a0c3', '00000000-0000-0000-0000-0000000000a0', 'Viejo', false),
  ('00000000-0000-0000-0000-00000000b0c1', '00000000-0000-0000-0000-0000000000b0', 'CrossFit B', true);

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a009","role":"authenticated"}', true);

-- ---------------------------------------------------------------------------
-- El admin arma la semana
-- ---------------------------------------------------------------------------

select lives_ok(
  $$ insert into public.plantillas_clase (id, gym_id, tipo_clase_id, coach_id, dia_semana, hora_inicio, cupo, vigente_desde) values
     ('00000000-0000-0000-0000-00000000a0a1', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0c1',
      '00000000-0000-0000-0000-0000000a0008', 1, '06:00', 15, '2027-01-04'),
     ('00000000-0000-0000-0000-00000000a0a2', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0c1',
      '00000000-0000-0000-0000-0000000a0009', 3, '06:00', 15, '2027-01-04') $$,
  'el admin crea clases con un coach o con otro admin'
);
select lives_ok(
  $$ insert into public.plantillas_clase (gym_id, tipo_clase_id, dia_semana, hora_inicio, duracion_min, cupo, vigente_desde) values
     ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0c2', 1, '06:00', 90, 8, '2027-01-04') $$,
  'otra clase a la misma hora, de otro tipo y sin coach'
);
select is(
  (select duracion_min from public.plantillas_clase where id = '00000000-0000-0000-0000-00000000a0a1'),
  60::smallint,
  'la duración por defecto es una hora'
);
select throws_ok(
  $$ insert into public.plantillas_clase (gym_id, tipo_clase_id, dia_semana, hora_inicio, cupo, vigente_desde) values
     ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0c1', 1, '06:00', 10, '2027-03-01') $$,
  '23P01', null,
  'la misma clase no se repite en fechas que se cruzan'
);
select lives_ok(
  $$ update public.plantillas_clase set vigente_hasta = '2027-02-28' where id = '00000000-0000-0000-0000-00000000a0a1';
     insert into public.plantillas_clase (gym_id, tipo_clase_id, dia_semana, hora_inicio, cupo, vigente_desde) values
     ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0c1', 1, '06:00', 20, '2027-03-01') $$,
  'cambiar el horario desde una fecha: la vieja termina y la nueva empieza'
);
select throws_ok(
  $$ insert into public.plantillas_clase (gym_id, tipo_clase_id, coach_id, dia_semana, hora_inicio, cupo) values
     ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0c1',
      '00000000-0000-0000-0000-0000000a0001', 2, '07:00', 15) $$,
  '22023', null,
  'un atleta no puede ser el coach'
);
select throws_ok(
  $$ insert into public.plantillas_clase (gym_id, tipo_clase_id, dia_semana, hora_inicio, cupo) values
     ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0c3', 2, '07:00', 15) $$,
  '22023', null,
  'un tipo de clase desactivado no se usa en una clase nueva'
);
select throws_ok(
  $$ insert into public.plantillas_clase (gym_id, tipo_clase_id, dia_semana, hora_inicio, cupo) values
     ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000b0c1', 2, '07:00', 15) $$,
  '23503', null,
  'el tipo de clase tiene que ser del mismo gym'
);
select throws_ok(
  $$ insert into public.plantillas_clase (gym_id, tipo_clase_id, dia_semana, hora_inicio, cupo) values
     ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0c1', 8, '07:00', 15) $$,
  '23514', null,
  'el día va de 1 (lunes) a 7 (domingo)'
);
select throws_ok(
  $$ insert into public.plantillas_clase (gym_id, tipo_clase_id, dia_semana, hora_inicio, cupo) values
     ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0c1', 2, '07:00', 0) $$,
  '23514', null,
  'el cupo es de al menos una persona'
);
select throws_ok(
  $$ insert into public.plantillas_clase (gym_id, tipo_clase_id, dia_semana, hora_inicio, cupo, vigente_desde, vigente_hasta) values
     ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0c1', 2, '07:00', 10, '2027-02-01', '2027-01-01') $$,
  '23514', null,
  'la vigencia no termina antes de empezar'
);

select lives_ok(
  $$ update public.plantillas_clase set cupo = 12, coach_id = '00000000-0000-0000-0000-0000000a0008'
     where id = '00000000-0000-0000-0000-00000000a0a2' $$,
  'el admin cambia el cupo y el coach'
);
select is(
  (select count(*) from public.auditoria where tabla = 'plantillas_clase'),
  6::bigint,
  'crear y editar queda en la auditoría'
);

-- ---------------------------------------------------------------------------
-- Quién lee y quién escribe
-- ---------------------------------------------------------------------------

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select is(
  (select count(*) from public.plantillas_clase),
  4::bigint,
  'el atleta, aunque esté pendiente, ve el horario'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a008","role":"authenticated"}', true);
update public.plantillas_clase set cupo = 99 where id = '00000000-0000-0000-0000-00000000a0a2';
select is(
  (select cupo from public.plantillas_clase where id = '00000000-0000-0000-0000-00000000a0a2'),
  12::smallint,
  'el coach no edita el horario'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000b009","role":"authenticated"}', true);
select is(
  (select count(*) from public.plantillas_clase),
  0::bigint,
  'el admin de otro gym no ve este horario'
);
select throws_ok(
  $$ insert into public.plantillas_clase (gym_id, tipo_clase_id, dia_semana, hora_inicio, cupo) values
     ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0c1', 2, '07:00', 15) $$,
  '42501', null,
  'ni crea clases en él'
);

select * from finish();
rollback;
