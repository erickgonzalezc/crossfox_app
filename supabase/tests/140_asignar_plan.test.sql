-- F2-04: el admin asigna un plan a mano. Criterio del plan: el admin asigna un
-- plan a un atleta en menos de un minuto. También las reglas de renovación que
-- decidió el dueño del gym el 2026-12-28.
begin;
create extension if not exists pgtap with schema extensions;

select plan(18);

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-00000000a001', 'ana@a.test'),
  ('00000000-0000-0000-0000-00000000a002', 'beto@a.test'),
  ('00000000-0000-0000-0000-00000000a003', 'carla@a.test'),
  ('00000000-0000-0000-0000-00000000a004', 'coach@a.test'),
  ('00000000-0000-0000-0000-00000000a005', 'admin@a.test'),
  ('00000000-0000-0000-0000-00000000b005', 'admin@b.test');

insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre) values
  ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a001', '{atleta}', 'pendiente', 'Ana'),
  ('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a002', '{atleta}', 'activo', 'Beto'),
  ('00000000-0000-0000-0000-0000000a0003', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a003', '{atleta}', 'inactivo', 'Carla'),
  ('00000000-0000-0000-0000-0000000a0004', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a004', '{coach}', 'activo', 'Coach'),
  ('00000000-0000-0000-0000-0000000a0005', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a005', '{admin}', 'activo', 'Admin'),
  ('00000000-0000-0000-0000-0000000b0005', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b005', '{admin}', 'activo', 'Admin B');

insert into public.planes (id, gym_id, nombre, precio, tipo_limite, vigencia, vigencia_unidad, activo) values
  ('00000000-0000-0000-0000-00000000a0d1', '00000000-0000-0000-0000-0000000000a0', 'Mensual', 35000, 'ilimitado', 30, 'dias', true),
  ('00000000-0000-0000-0000-00000000a0d2', '00000000-0000-0000-0000-0000000000a0', 'Viejo', 20000, 'ilimitado', 30, 'dias', false);

-- Beto: su mensualidad venció hace 11 días.
insert into public.membresias (gym_id, miembro_id, plan_id, inicio) values
  ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-00000000a0d1', current_date - 40);

set local role authenticated;

-- ---------------------------------------------------------------------------
-- Solo el admin del gym asigna
-- ---------------------------------------------------------------------------

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a002","role":"authenticated"}', true);
select throws_ok(
  $$ select public.asignar_plan('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-00000000a0d1') $$,
  '42501', null,
  'el atleta no se asigna un plan'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a004","role":"authenticated"}', true);
select throws_ok(
  $$ select public.asignar_plan('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-00000000a0d1') $$,
  '42501', null,
  'el coach no asigna planes'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000b005","role":"authenticated"}', true);
select throws_ok(
  $$ select public.asignar_plan('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-00000000a0d1') $$,
  '42501', null,
  'el admin de otro gym no asigna planes en el gym A'
);

-- ---------------------------------------------------------------------------
-- Primera membresía: empieza hoy y activa la cuenta pendiente
-- ---------------------------------------------------------------------------

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a005","role":"authenticated"}', true);

select is(
  public.inicio_sugerido('00000000-0000-0000-0000-0000000a0001'),
  current_date,
  'sin membresías, la primera empieza hoy'
);

create temporary table asignada as
  select public.asignar_plan('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-00000000a0d1') as id;

select results_eq(
  $$ select inicio, fin, asignada_por from public.membresias where id = (select id from asignada) $$,
  $$ values (current_date, current_date + 29, '00000000-0000-0000-0000-0000000a0005'::uuid) $$,
  'el admin asigna el plan: 30 días desde hoy, y queda quién lo asignó'
);
select is(
  (select estado from public.miembros where id = '00000000-0000-0000-0000-0000000a0001'),
  'activo',
  'asignar un plan activa la cuenta pendiente'
);
select ok(
  exists (select 1 from public.auditoria where accion = 'activar_cuenta' and registro_id = '00000000-0000-0000-0000-0000000a0001'),
  'la activación queda en la auditoría'
);

-- ---------------------------------------------------------------------------
-- Renovar antes de que venza: empieza el día después
-- ---------------------------------------------------------------------------

select is(
  public.inicio_sugerido('00000000-0000-0000-0000-0000000a0001'),
  current_date + 30,
  'renovar antes de que venza: empieza el día después del fin'
);
create temporary table renovada as
  select public.asignar_plan('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-00000000a0d1') as id;
select is(
  (select inicio from public.membresias where id = (select id from renovada)),
  current_date + 30,
  'la renovación queda programada sin traslaparse'
);

-- ---------------------------------------------------------------------------
-- Pagar tarde: según la opción del gym
-- ---------------------------------------------------------------------------

select is(
  public.inicio_sugerido('00000000-0000-0000-0000-0000000a0002'),
  current_date - 10,
  'por defecto (continua), pagar tarde sigue desde el vencimiento'
);

reset role;
update public.gyms set configuracion = configuracion || '{"renovacion":"desde_pago"}' where id = '00000000-0000-0000-0000-0000000000a0';
set local role authenticated;
select is(
  public.inicio_sugerido('00000000-0000-0000-0000-0000000a0002'),
  current_date,
  'con la opción desde_pago, empieza el día del pago'
);

reset role;
select throws_ok(
  $$ update public.gyms set configuracion = '{"renovacion":"cuando_sea"}' where id = '00000000-0000-0000-0000-0000000000a0' $$,
  '23514', null,
  'la opción de renovación solo acepta valores conocidos'
);
set local role authenticated;

-- ---------------------------------------------------------------------------
-- Lo que no se puede asignar
-- ---------------------------------------------------------------------------

select throws_ok(
  $$ select public.asignar_plan('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-00000000a0d2') $$,
  '22023', null,
  'un plan desactivado no se asigna'
);
select throws_ok(
  $$ select public.asignar_plan('00000000-0000-0000-0000-0000000a0003', '00000000-0000-0000-0000-00000000a0d1') $$,
  '22023', null,
  'a una cuenta inactiva no se le asigna plan'
);
select throws_ok(
  $$ select public.asignar_plan('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-00000000a0d1', current_date + 5) $$,
  '23P01', null,
  'una fecha elegida a mano tampoco puede traslaparse'
);

-- ---------------------------------------------------------------------------
-- Cancelar
-- ---------------------------------------------------------------------------

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a004","role":"authenticated"}', true);
select throws_ok(
  $$ select public.cancelar_membresia((select id from renovada)) $$,
  '42501', null,
  'el coach no cancela membresías'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a005","role":"authenticated"}', true);
do $$ begin perform public.cancelar_membresia((select id from renovada)); end $$;
select is(
  (select estado from public.membresias where id = (select id from renovada)),
  'cancelada',
  'el admin cancela una membresía; no se borra'
);
select is(
  public.inicio_sugerido('00000000-0000-0000-0000-0000000a0001'),
  current_date + 30,
  'la renovación cancelada no cuenta: la próxima vuelve a empezar al terminar la primera'
);

select * from finish();
rollback;
