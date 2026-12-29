-- F2-05: el atleta reporta su pago; queda pendiente. F2-15: los comprobantes
-- no son públicos. También el pago en efectivo que registra el admin.
begin;
create extension if not exists pgtap with schema extensions;

select plan(27);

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
  ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a001', '{atleta}', 'activo', 'Ana'),
  ('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a002', '{atleta}', 'pendiente', 'Beto'),
  ('00000000-0000-0000-0000-0000000a0003', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a003', '{atleta}', 'inactivo', 'Carla'),
  ('00000000-0000-0000-0000-0000000a0004', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a004', '{coach}', 'activo', 'Coach'),
  ('00000000-0000-0000-0000-0000000a0005', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a005', '{admin}', 'activo', 'Admin'),
  ('00000000-0000-0000-0000-0000000b0005', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b005', '{admin}', 'activo', 'Admin B');

insert into public.planes (id, gym_id, nombre, precio, tipo_limite, vigencia, activo) values
  ('00000000-0000-0000-0000-00000000a0d1', '00000000-0000-0000-0000-0000000000a0', 'Mensual', 35000, 'ilimitado', 1, true),
  ('00000000-0000-0000-0000-00000000a0d2', '00000000-0000-0000-0000-0000000000a0', 'Viejo', 20000, 'ilimitado', 1, false);

-- Ana tiene su mensualidad corriendo desde hace 10 días.
insert into public.membresias (gym_id, miembro_id, plan_id, inicio) values
  ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-00000000a0d1', current_date - 10);

-- Un comprobante que Beto ya subió.
insert into storage.objects (bucket_id, name) values
  ('comprobantes', '00000000-0000-0000-0000-0000000000a0/00000000-0000-0000-0000-0000000a0002/viejo.jpg');

set local role authenticated;

-- ---------------------------------------------------------------------------
-- Comprobantes (F2-15)
-- ---------------------------------------------------------------------------

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select lives_ok(
  $$ insert into storage.objects (bucket_id, name)
     values ('comprobantes', '00000000-0000-0000-0000-0000000000a0/00000000-0000-0000-0000-0000000a0001/pago.jpg') $$,
  'el atleta sube su comprobante a su carpeta'
);
select throws_ok(
  $$ insert into storage.objects (bucket_id, name)
     values ('comprobantes', '00000000-0000-0000-0000-0000000000a0/00000000-0000-0000-0000-0000000a0002/falso.jpg') $$,
  '42501', null,
  'no puede subirlo a la carpeta de otro'
);
select is(
  (select count(*) from storage.objects where bucket_id = 'comprobantes'),
  1::bigint,
  'el atleta solo ve sus comprobantes'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a004","role":"authenticated"}', true);
select is(
  (select count(*) from storage.objects where bucket_id = 'comprobantes'),
  0::bigint,
  'el coach no ve comprobantes'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a005","role":"authenticated"}', true);
select is(
  (select count(*) from storage.objects where bucket_id = 'comprobantes'),
  2::bigint,
  'el admin ve los comprobantes de su gym'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000b005","role":"authenticated"}', true);
select is(
  (select count(*) from storage.objects where bucket_id = 'comprobantes'),
  0::bigint,
  'el admin de otro gym no ve ninguno'
);

-- ---------------------------------------------------------------------------
-- El atleta reporta su pago (F2-05)
-- ---------------------------------------------------------------------------

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);

create temporary table reportado as
  select public.reportar_pago(
    '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0d1', 35000, current_date, 'sinpe',
    '00000000-0000-0000-0000-0000000000a0/00000000-0000-0000-0000-0000000a0001/pago.jpg') as id;

select results_eq(
  $$ select estado, metodo, moneda, membresia_id, registrado_por from public.pagos where id = (select id from reportado) $$,
  $$ values ('pendiente'::text, 'sinpe'::text, 'CRC'::text, null::uuid, '00000000-0000-0000-0000-0000000a0001'::uuid) $$,
  'el pago reportado queda pendiente, sin membresía todavía'
);
select throws_ok(
  $$ select public.reportar_pago('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0d1', 35000,
       current_date, 'sinpe', '00000000-0000-0000-0000-0000000000a0/00000000-0000-0000-0000-0000000a0001/pago.jpg') $$,
  '23505', null,
  'un solo pago en revisión a la vez'
);
select throws_ok(
  $$ select public.reportar_pago('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0d1', 35000,
       current_date, 'efectivo', '00000000-0000-0000-0000-0000000000a0/00000000-0000-0000-0000-0000000a0001/pago.jpg') $$,
  '22023', null,
  'el efectivo no lo reporta el atleta'
);
select throws_ok(
  $$ select public.reportar_pago('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0d1', 35000,
       current_date + 1, 'sinpe', '00000000-0000-0000-0000-0000000000a0/00000000-0000-0000-0000-0000000a0001/pago.jpg') $$,
  '22023', null,
  'la fecha del pago no puede ser futura'
);
select throws_ok(
  $$ select public.reportar_pago('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0d1', 35000,
       current_date, 'sinpe', '00000000-0000-0000-0000-0000000000a0/00000000-0000-0000-0000-0000000a0002/viejo.jpg') $$,
  '22023', null,
  'el comprobante tiene que ser de su carpeta'
);
select is(
  (select count(*) from public.pagos where miembro_id <> '00000000-0000-0000-0000-0000000a0001'),
  0::bigint,
  'el atleta solo ve sus pagos'
);
select throws_ok(
  $$ insert into public.pagos (gym_id, miembro_id, plan_id, monto, moneda, fecha_pago, metodo, comprobante_path)
     values ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0001',
       '00000000-0000-0000-0000-00000000a0d1', 1, 'CRC', current_date, 'sinpe', 'x') $$,
  '42501', null,
  'nadie escribe la tabla de pagos directo'
);

-- Beto (pendiente) también puede reportar, pero con plan activo y comprobante subido.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a002","role":"authenticated"}', true);
select throws_ok(
  $$ select public.reportar_pago('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0d2', 20000,
       current_date, 'sinpe', '00000000-0000-0000-0000-0000000000a0/00000000-0000-0000-0000-0000000a0002/viejo.jpg') $$,
  '22023', null,
  'no se paga un plan desactivado'
);
select throws_ok(
  $$ select public.reportar_pago('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0d1', 35000,
       current_date, 'sinpe', '00000000-0000-0000-0000-0000000000a0/00000000-0000-0000-0000-0000000a0002/no-existe.jpg') $$,
  '22023', null,
  'el comprobante tiene que estar subido'
);
select throws_ok(
  $$ select * from public.periodo_de_pago('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-00000000a0d1', current_date) $$,
  '42501', null,
  'un atleta no consulta el periodo de otro'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a003","role":"authenticated"}', true);
select throws_ok(
  $$ select public.reportar_pago('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0d1', 35000,
       current_date, 'sinpe', '00000000-0000-0000-0000-0000000000a0/00000000-0000-0000-0000-0000000a0003/pago.jpg') $$,
  '42501', null,
  'una cuenta inactiva no reporta pagos'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000b005","role":"authenticated"}', true);
select throws_ok(
  $$ select * from public.periodo_de_pago('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-00000000a0d1', current_date) $$,
  '42501', null,
  'el admin de otro gym tampoco'
);

-- El periodo que verá Ana: sigue el día después de su mensualidad actual.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select is(
  (select inicio from public.periodo_de_pago('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-00000000a0d1', current_date)),
  (select fin + 1 from public.membresias where miembro_id = '00000000-0000-0000-0000-0000000a0001'),
  'pagar antes de que venza cubre desde el día después del vencimiento'
);

select is(
  (select jsonb_array_length(d -> 'pagos') + jsonb_array_length(d -> 'membresias')
   from (select public.exportar_mis_datos('00000000-0000-0000-0000-0000000000a0') as d) x),
  2,
  'la exportación de datos incluye pagos y membresías'
);

-- ---------------------------------------------------------------------------
-- Pago en efectivo: lo registra el admin
-- ---------------------------------------------------------------------------

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a004","role":"authenticated"}', true);
select throws_ok(
  $$ select public.registrar_pago_efectivo('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-00000000a0d1', 35000, current_date) $$,
  '42501', null,
  'el coach no registra pagos'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a005","role":"authenticated"}', true);
select throws_ok(
  $$ select public.registrar_pago_efectivo('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-00000000a0d1', 35000, current_date + 1) $$,
  '22023', null,
  'un pago en efectivo no puede tener fecha futura'
);
select throws_ok(
  $$ select public.registrar_pago_efectivo('00000000-0000-0000-0000-0000000a0003', '00000000-0000-0000-0000-00000000a0d1', 35000, current_date) $$,
  '22023', null,
  'ni registrarse a una cuenta inactiva'
);

create temporary table efectivo as
  select public.registrar_pago_efectivo('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-00000000a0d1', 35000, current_date) as id;

select results_eq(
  $$ select p.estado, p.metodo, p.revisado_por, m.inicio, m.plan_nombre
     from public.pagos p join public.membresias m on m.id = p.membresia_id
     where p.id = (select id from efectivo) $$,
  $$ values ('aprobado'::text, 'efectivo'::text, '00000000-0000-0000-0000-0000000a0005'::uuid, current_date, 'Mensual'::text) $$,
  'el efectivo queda aprobado y crea la membresía desde hoy'
);
select is(
  (select estado from public.miembros where id = '00000000-0000-0000-0000-0000000a0002'),
  'activo',
  'y activa la cuenta pendiente'
);
select is(
  (select count(*) from public.pagos),
  2::bigint,
  'el admin ve los pagos de su gym'
);
select is(
  (select string_agg(accion, ', ' order by accion) from public.auditoria where tabla = 'pagos'),
  'registrar_pago_efectivo, reportar_pago',
  'cada pago queda en la auditoría'
);

select * from finish();
rollback;
