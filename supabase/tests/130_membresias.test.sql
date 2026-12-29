-- F2-03: membresías. Criterio del plan: un atleta tiene como máximo una
-- membresía activa. También F2-10 (condiciones congeladas) y F2-02 (un plan
-- desactivado no se asigna).
begin;
create extension if not exists pgtap with schema extensions;

select plan(20);

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-00000000a001', 'ana@a.test'),
  ('00000000-0000-0000-0000-00000000a002', 'beto@a.test'),
  ('00000000-0000-0000-0000-00000000a003', 'coach@a.test'),
  ('00000000-0000-0000-0000-00000000a004', 'admin@a.test'),
  ('00000000-0000-0000-0000-00000000b004', 'admin@b.test');

insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre) values
  ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a001', '{atleta}', 'activo', 'Ana'),
  ('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a002', '{atleta}', 'activo', 'Beto'),
  ('00000000-0000-0000-0000-0000000a0003', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a003', '{coach}', 'activo', 'Coach'),
  ('00000000-0000-0000-0000-0000000a0004', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a004', '{admin}', 'activo', 'Admin'),
  ('00000000-0000-0000-0000-0000000b0004', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b004', '{admin}', 'activo', 'Admin B');

insert into public.tipos_clase (id, gym_id, nombre) values
  ('00000000-0000-0000-0000-00000000a0c1', '00000000-0000-0000-0000-0000000000a0', 'CrossFit');

insert into public.planes (id, gym_id, nombre, precio, tipo_limite, clases_paquete, vigencia, vigencia_unidad, activo) values
  ('00000000-0000-0000-0000-00000000a0d1', '00000000-0000-0000-0000-0000000000a0', 'Ilimitado', 35000, 'ilimitado', null, 30, 'dias', true),
  ('00000000-0000-0000-0000-00000000a0d2', '00000000-0000-0000-0000-0000000000a0', 'Paquete 10', 25000, 'paquete', 10, 60, 'dias', true),
  ('00000000-0000-0000-0000-00000000a0d3', '00000000-0000-0000-0000-0000000000a0', 'Viejo', 20000, 'ilimitado', null, 30, 'dias', false),
  ('00000000-0000-0000-0000-00000000b0d1', '00000000-0000-0000-0000-0000000000b0', 'Plan B', 10000, 'ilimitado', null, 30, 'dias', true);

insert into public.planes_tipos_clase (gym_id, plan_id, tipo_clase_id) values
  ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0d2', '00000000-0000-0000-0000-00000000a0c1');

-- ---------------------------------------------------------------------------
-- Copia congelada del plan (F2-10)
-- ---------------------------------------------------------------------------

-- Ana: ilimitado de enero. Trae datos falsos del plan para ver que se ignoran.
insert into public.membresias (id, gym_id, miembro_id, plan_id, inicio, plan_nombre, precio, moneda, tipo_limite) values
  ('00000000-0000-0000-0000-00000000a0e1', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0001',
   '00000000-0000-0000-0000-00000000a0d1', '2027-01-01', 'Gratis', 0, 'USD', 'paquete');

select results_eq(
  $$ select plan_nombre, precio, moneda, tipo_limite, fin, clases_restantes
     from public.membresias where id = '00000000-0000-0000-0000-00000000a0e1' $$,
  $$ values ('Ilimitado'::text, 35000::numeric(12,2), 'CRC'::text, 'ilimitado'::text, date '2027-01-30', null::int) $$,
  'la membresía copia el plan y calcula el fin con la vigencia'
);

-- Beto: paquete de 10 clases.
insert into public.membresias (id, gym_id, miembro_id, plan_id, inicio) values
  ('00000000-0000-0000-0000-00000000a0e2', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0002',
   '00000000-0000-0000-0000-00000000a0d2', '2027-01-01');

select results_eq(
  $$ select clases_paquete, clases_restantes, tipos_clase_ids, fin
     from public.membresias where id = '00000000-0000-0000-0000-00000000a0e2' $$,
  $$ values (10, 10, array['00000000-0000-0000-0000-00000000a0c1']::uuid[], date '2027-03-01') $$,
  'un paquete empieza con todas sus clases y guarda los tipos permitidos'
);

update public.planes set precio = 40000, vigencia = 15 where id = '00000000-0000-0000-0000-00000000a0d1';
select is(
  (select precio from public.membresias where id = '00000000-0000-0000-0000-00000000a0e1'),
  35000::numeric(12,2),
  'cambiar el precio del plan no altera la membresía activa'
);

select throws_ok(
  $$ update public.membresias set precio = 1 where id = '00000000-0000-0000-0000-00000000a0e1' $$,
  '22023', null,
  'las condiciones copiadas no se cambian después'
);

-- ---------------------------------------------------------------------------
-- Una sola membresía vigente a la vez
-- ---------------------------------------------------------------------------

select throws_ok(
  $$ insert into public.membresias (gym_id, miembro_id, plan_id, inicio) values
       ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0001',
        '00000000-0000-0000-0000-00000000a0d2', '2027-01-15') $$,
  '23P01', null,
  'un atleta no puede tener dos membresías vigentes que se traslapen'
);
select throws_ok(
  $$ insert into public.membresias (gym_id, miembro_id, plan_id, inicio) values
       ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0001',
        '00000000-0000-0000-0000-00000000a0d2', '2027-01-30') $$,
  '23P01', null,
  'ni por un día'
);
select lives_ok(
  $$ insert into public.membresias (gym_id, miembro_id, plan_id, inicio) values
       ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0001',
        '00000000-0000-0000-0000-00000000a0d1', '2027-01-31') $$,
  'la renovación puede empezar el día después de que termina la actual'
);

update public.membresias
set estado = 'cancelada', cancelada_en = now()
where id = '00000000-0000-0000-0000-00000000a0e1';
select lives_ok(
  $$ insert into public.membresias (gym_id, miembro_id, plan_id, inicio, fin) values
       ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0001',
        '00000000-0000-0000-0000-00000000a0d2', '2027-01-10', '2027-01-30') $$,
  'una membresía cancelada no cuenta: se puede asignar otra en esas fechas'
);

-- ---------------------------------------------------------------------------
-- Reglas de los datos
-- ---------------------------------------------------------------------------

select throws_ok(
  $$ insert into public.membresias (gym_id, miembro_id, plan_id, inicio) values
       ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0002',
        '00000000-0000-0000-0000-00000000a0d3', '2027-06-01') $$,
  '22023', null,
  'un plan desactivado no se puede asignar'
);
select throws_ok(
  $$ insert into public.membresias (gym_id, miembro_id, plan_id, inicio) values
       ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0002',
        '00000000-0000-0000-0000-00000000b0d1', '2027-06-01') $$,
  '23503', null,
  'no se asigna un plan de otro gym'
);
select throws_ok(
  $$ insert into public.membresias (gym_id, miembro_id, plan_id, inicio, fin) values
       ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0002',
        '00000000-0000-0000-0000-00000000a0d1', '2027-06-01', '2027-05-01') $$,
  '23514', null,
  'el fin no puede ser antes del inicio'
);
select throws_ok(
  $$ update public.membresias set clases_restantes = -1 where id = '00000000-0000-0000-0000-00000000a0e2' $$,
  '23514', null,
  'las clases restantes no bajan de cero'
);
select throws_ok(
  $$ update public.membresias set estado = 'cancelada' where id = '00000000-0000-0000-0000-00000000a0e2' $$,
  '23514', null,
  'una cancelación guarda cuándo fue'
);

select ok(
  (select count(*) from public.auditoria where tabla = 'membresias' and accion = 'crear_membresia') = 4,
  'crear una membresía queda en la auditoría'
);

-- ---------------------------------------------------------------------------
-- Quién ve qué
-- ---------------------------------------------------------------------------

set local role authenticated;

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select is(
  (select count(*) from public.membresias where miembro_id <> '00000000-0000-0000-0000-0000000a0001'),
  0::bigint,
  'el atleta no ve las membresías de otros'
);
select is(
  (select count(*) from public.membresias),
  3::bigint,
  'el atleta ve las suyas, también la cancelada'
);
select throws_ok(
  $$ update public.membresias set clases_restantes = 99 where id = '00000000-0000-0000-0000-00000000a0e2' $$,
  '42501', null,
  'nadie cambia una membresía directo'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a003","role":"authenticated"}', true);
select is(
  (select count(*) from public.membresias),
  0::bigint,
  'el coach no lee la tabla (verá si un atleta está al día por función, en la fase 3)'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a004","role":"authenticated"}', true);
select is(
  (select count(*) from public.membresias),
  4::bigint,
  'el admin ve todas las membresías de su gym'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000b004","role":"authenticated"}', true);
select is(
  (select count(*) from public.membresias),
  0::bigint,
  'el admin de otro gym no ve ninguna'
);

select * from finish();
rollback;
