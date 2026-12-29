-- F2-07: el admin aprueba o rechaza los pagos pendientes; al aprobar se activa
-- o extiende la membresía. F2-11: dos clics en aprobar no la extienden dos
-- veces.
begin;
create extension if not exists pgtap with schema extensions;

select plan(17);

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-00000000a001', 'ana@a.test'),
  ('00000000-0000-0000-0000-00000000a002', 'beto@a.test'),
  ('00000000-0000-0000-0000-00000000a003', 'dani@a.test'),
  ('00000000-0000-0000-0000-00000000a004', 'coach@a.test'),
  ('00000000-0000-0000-0000-00000000a005', 'admin@a.test'),
  ('00000000-0000-0000-0000-00000000b005', 'admin@b.test');

insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre) values
  ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a001', '{atleta}', 'activo', 'Ana'),
  ('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a002', '{atleta}', 'pendiente', 'Beto'),
  ('00000000-0000-0000-0000-0000000a0003', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a003', '{atleta}', 'activo', 'Dani'),
  ('00000000-0000-0000-0000-0000000a0004', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a004', '{coach}', 'activo', 'Coach'),
  ('00000000-0000-0000-0000-0000000a0005', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a005', '{admin}', 'activo', 'Admin'),
  ('00000000-0000-0000-0000-0000000b0005', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b005', '{admin}', 'activo', 'Admin B');

insert into public.planes (id, gym_id, nombre, precio, tipo_limite, vigencia) values
  ('00000000-0000-0000-0000-00000000a0d1', '00000000-0000-0000-0000-0000000000a0', 'Mensual', 35000, 'ilimitado', 1),
  ('00000000-0000-0000-0000-00000000a0d2', '00000000-0000-0000-0000-0000000000a0', 'Trimestral', 95000, 'ilimitado', 3);

-- Ana tiene su mensualidad corriendo y pagó la siguiente por adelantado.
insert into public.membresias (gym_id, miembro_id, plan_id, inicio) values
  ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-00000000a0d1', current_date - 10);

insert into public.pagos (id, gym_id, miembro_id, plan_id, monto, moneda, fecha_pago, metodo, comprobante_path) values
  ('00000000-0000-0000-0000-00000000a0f1', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0001',
   '00000000-0000-0000-0000-00000000a0d1', 35000, 'CRC', current_date, 'sinpe',
   '00000000-0000-0000-0000-0000000000a0/00000000-0000-0000-0000-0000000a0001/1.jpg'),
  ('00000000-0000-0000-0000-00000000a0f2', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0002',
   '00000000-0000-0000-0000-00000000a0d1', 35000, 'CRC', current_date, 'transferencia',
   '00000000-0000-0000-0000-0000000000a0/00000000-0000-0000-0000-0000000a0002/1.jpg'),
  ('00000000-0000-0000-0000-00000000a0f3', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0003',
   '00000000-0000-0000-0000-00000000a0d2', 95000, 'CRC', current_date, 'sinpe',
   '00000000-0000-0000-0000-0000000000a0/00000000-0000-0000-0000-0000000a0003/1.jpg');

set local role authenticated;

-- ---------------------------------------------------------------------------
-- Solo el admin del gym revisa pagos
-- ---------------------------------------------------------------------------

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select throws_ok(
  $$ select public.aprobar_pago('00000000-0000-0000-0000-00000000a0f1') $$,
  '42501', null,
  'el atleta no aprueba su propio pago'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a004","role":"authenticated"}', true);
select throws_ok(
  $$ select public.aprobar_pago('00000000-0000-0000-0000-00000000a0f1') $$,
  '42501', null,
  'el coach no aprueba pagos'
);
select throws_ok(
  $$ select public.rechazar_pago('00000000-0000-0000-0000-00000000a0f1', 'No se ve el monto') $$,
  '42501', null,
  'ni los rechaza'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000b005","role":"authenticated"}', true);
select throws_ok(
  $$ select public.aprobar_pago('00000000-0000-0000-0000-00000000a0f1') $$,
  '42501', null,
  'el admin de otro gym tampoco'
);

-- ---------------------------------------------------------------------------
-- Aprobar extiende la membresía, una sola vez
-- ---------------------------------------------------------------------------

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a005","role":"authenticated"}', true);

create temporary table primera as select public.aprobar_pago('00000000-0000-0000-0000-00000000a0f1') as id;
create temporary table segunda as select public.aprobar_pago('00000000-0000-0000-0000-00000000a0f1') as id;

select results_eq(
  $$ select p.estado, p.revisado_por, m.inicio
     from public.pagos p join public.membresias m on m.id = p.membresia_id
     where p.id = '00000000-0000-0000-0000-00000000a0f1' $$,
  $$ select 'aprobado'::text, '00000000-0000-0000-0000-0000000a0005'::uuid, fin + 1
     from public.membresias
     where miembro_id = '00000000-0000-0000-0000-0000000a0001' and inicio = current_date - 10 $$,
  'aprobar extiende la membresía: la nueva empieza el día después de la actual'
);
select is(
  (select id from segunda),
  (select id from primera),
  'un segundo clic devuelve la misma membresía'
);
select is(
  (select count(*) from public.membresias where miembro_id = '00000000-0000-0000-0000-0000000a0001'),
  2::bigint,
  'y no crea otra: dos clics no extienden dos veces'
);
select is(
  (select count(*) from public.auditoria where accion = 'aprobar_pago'),
  1::bigint,
  'la aprobación queda una vez en la auditoría'
);

-- ---------------------------------------------------------------------------
-- Rechazar con motivo
-- ---------------------------------------------------------------------------

select throws_ok(
  $$ select public.rechazar_pago('00000000-0000-0000-0000-00000000a0f2', '  ') $$,
  '22023', null,
  'rechazar exige un motivo'
);
select lives_ok(
  $$ select public.rechazar_pago('00000000-0000-0000-0000-00000000a0f2', '  No se ve el monto en la foto ') $$,
  'el admin rechaza con motivo'
);
select results_eq(
  $$ select estado, motivo_rechazo, membresia_id from public.pagos where id = '00000000-0000-0000-0000-00000000a0f2' $$,
  $$ values ('rechazado'::text, 'No se ve el monto en la foto'::text, null::uuid) $$,
  'el rechazo guarda el motivo y no crea membresía'
);
select throws_ok(
  $$ select public.aprobar_pago('00000000-0000-0000-0000-00000000a0f2') $$,
  '22023', null,
  'un pago rechazado ya no se aprueba'
);
select throws_ok(
  $$ select public.rechazar_pago('00000000-0000-0000-0000-00000000a0f1', 'Otra vez') $$,
  '22023', null,
  'un pago aprobado ya no se rechaza'
);

-- Beto puede reportar de nuevo, y esta vez el admin elige la fecha de inicio.
reset role;
insert into public.pagos (id, gym_id, miembro_id, plan_id, monto, moneda, fecha_pago, metodo, comprobante_path) values
  ('00000000-0000-0000-0000-00000000a0f4', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0002',
   '00000000-0000-0000-0000-00000000a0d1', 35000, 'CRC', current_date, 'sinpe',
   '00000000-0000-0000-0000-0000000000a0/00000000-0000-0000-0000-0000000a0002/2.jpg');
set local role authenticated;

create temporary table elegida as
  select public.aprobar_pago('00000000-0000-0000-0000-00000000a0f4', current_date + 3) as id;
select is(
  (select inicio from public.membresias where id = (select id from elegida)),
  current_date + 3,
  'el admin puede elegir otra fecha de inicio al aprobar'
);
select is(
  (select estado from public.miembros where id = '00000000-0000-0000-0000-0000000a0002'),
  'activo',
  'aprobar el primer pago activa la cuenta pendiente'
);

-- Dani pagó un plan que el admin desactivó después.
reset role;
update public.planes set activo = false where id = '00000000-0000-0000-0000-00000000a0d2';
set local role authenticated;
select throws_ok(
  $$ select public.aprobar_pago('00000000-0000-0000-0000-00000000a0f3') $$,
  '22023', null,
  'no se aprueba un pago de un plan desactivado'
);
select is(
  (select estado from public.pagos where id = '00000000-0000-0000-0000-00000000a0f3'),
  'pendiente',
  'y el pago sigue pendiente para rechazarlo con motivo'
);

select * from finish();
rollback;
