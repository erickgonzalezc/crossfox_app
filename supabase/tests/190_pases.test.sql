-- F2-13: pases de visitante (drop-in) y clase suelta. Un pase empieza el día
-- del pago y no cuenta para "seguir desde el vencimiento" de una mensualidad.
begin;
create extension if not exists pgtap with schema extensions;

select plan(16);

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-00000000a001', 'vale@a.test'),
  ('00000000-0000-0000-0000-00000000a002', 'memo@a.test'),
  ('00000000-0000-0000-0000-00000000a003', 'nico@a.test'),
  ('00000000-0000-0000-0000-00000000a004', 'olga@a.test'),
  ('00000000-0000-0000-0000-00000000a009', 'admin@a.test');

insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre) values
  -- Vale es una visitante: se registró con el código y su cuenta está pendiente.
  ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a001', '{atleta}', 'pendiente', 'Vale'),
  ('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a002', '{atleta}', 'activo', 'Memo'),
  ('00000000-0000-0000-0000-0000000a0003', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a003', '{atleta}', 'activo', 'Nico'),
  ('00000000-0000-0000-0000-0000000a0004', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a004', '{atleta}', 'activo', 'Olga'),
  ('00000000-0000-0000-0000-0000000a0009', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a009', '{admin}', 'activo', 'Admin');

insert into public.planes (id, gym_id, nombre, precio, tipo_limite, clases_paquete, vigencia, vigencia_unidad, es_pase) values
  ('00000000-0000-0000-0000-00000000a0d1', '00000000-0000-0000-0000-0000000000a0', 'Treinta', 35000, 'ilimitado', null, 30, 'dias', false),
  ('00000000-0000-0000-0000-00000000a0d2', '00000000-0000-0000-0000-0000000000a0', 'Clase suelta', 5000, 'paquete', 1, 1, 'dias', true);

insert into public.membresias (id, gym_id, miembro_id, plan_id, inicio) values
  -- Memo: vino de visita hace un mes.
  ('00000000-0000-0000-0000-00000000a0e1', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-00000000a0d2', current_date - 30),
  -- Nico: su mensualidad venció hace 11 días y hace 5 tomó una clase suelta.
  ('00000000-0000-0000-0000-00000000a0e2', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0003', '00000000-0000-0000-0000-00000000a0d1', current_date - 40),
  ('00000000-0000-0000-0000-00000000a0e3', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0003', '00000000-0000-0000-0000-00000000a0d2', current_date - 5),
  -- Olga: mensualidad vigente, le quedan 20 días.
  ('00000000-0000-0000-0000-00000000a0e4', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0004', '00000000-0000-0000-0000-00000000a0d1', current_date - 10);

-- ---------------------------------------------------------------------------
-- El plan
-- ---------------------------------------------------------------------------

select throws_ok(
  $$ insert into public.planes (gym_id, nombre, precio, tipo_limite, vigencia, vigencia_unidad, es_pase)
     values ('00000000-0000-0000-0000-0000000000a0', 'Pase raro', 5000, 'ilimitado', 1, 'dias', true) $$,
  '23514', null,
  'un pase es un paquete de clases'
);
select throws_ok(
  $$ insert into public.planes (gym_id, nombre, precio, tipo_limite, clases_paquete, vigencia, vigencia_unidad, es_pase)
     values ('00000000-0000-0000-0000-0000000000a0', 'Pase mensual', 5000, 'paquete', 4, 1, 'meses', true) $$,
  '23514', null,
  'un pase dura días, no meses'
);

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a009","role":"authenticated"}', true);

select lives_ok(
  $$ insert into public.planes (gym_id, nombre, precio, tipo_limite, clases_paquete, vigencia, vigencia_unidad, es_pase)
     values ('00000000-0000-0000-0000-0000000000a0', 'Drop-in semana', 15000, 'paquete', 3, 7, 'dias', true) $$,
  'el admin crea un pase'
);
select throws_ok(
  $$ update public.planes set es_pase = false where id = '00000000-0000-0000-0000-00000000a0d2' $$,
  '42501', null,
  'un plan no deja de ser pase (ni pasa a serlo) después de crearlo'
);

-- ---------------------------------------------------------------------------
-- La fecha de inicio
-- ---------------------------------------------------------------------------

select is(
  public.inicio_sugerido('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-00000000a0d1'),
  current_date,
  'quien solo tuvo un pase empieza su mensualidad hoy, no desde el pase'
);
select is(
  public.inicio_sugerido('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-00000000a0d2'),
  current_date,
  'otro pase empieza hoy'
);
select is(
  public.inicio_sugerido('00000000-0000-0000-0000-0000000a0003', '00000000-0000-0000-0000-00000000a0d1'),
  current_date - 4,
  'pagando tarde, la mensualidad sigue desde el vencimiento sin pisar el pase'
);
select is(
  public.inicio_sugerido('00000000-0000-0000-0000-0000000a0003', '00000000-0000-0000-0000-00000000a0d2'),
  current_date,
  'un pase nunca sigue desde el vencimiento'
);
select is(
  public.inicio_sugerido('00000000-0000-0000-0000-0000000a0004', '00000000-0000-0000-0000-00000000a0d2'),
  current_date + 20,
  'con una mensualidad vigente, el pase va después, sin traslaparse'
);
select is(
  public.inicio_sugerido('00000000-0000-0000-0000-0000000a0003'),
  current_date - 4,
  'sin plan, se calcula como una mensualidad'
);
select is(
  (select fin from public.periodo_de_pago('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-00000000a0d2', current_date)),
  current_date,
  'una clase suelta cubre solo el día del pago'
);

-- ---------------------------------------------------------------------------
-- La visitante paga en efectivo
-- ---------------------------------------------------------------------------

create temporary table pago_vale as
  select public.registrar_pago_efectivo(
    '00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-00000000a0d2', 5000, current_date) as id;

select is(
  (select m.inicio::text || '..' || m.fin::text || ' clases=' || m.clases_restantes
   from public.membresias m join public.pagos p on p.membresia_id = m.id
   where p.id = (select id from pago_vale)),
  current_date::text || '..' || current_date::text || ' clases=1',
  'la clase suelta queda para hoy, con una clase'
);
select is(
  (select estado from public.miembros where id = '00000000-0000-0000-0000-0000000a0001'),
  'activo',
  'pagar el pase activa la cuenta de la visitante'
);
select is(
  (select estado from public.estado_membresias('00000000-0000-0000-0000-0000000000a0')
   where miembro_id = '00000000-0000-0000-0000-0000000a0001'),
  'activa',
  'un pase no se avisa "por vencer"'
);

-- ---------------------------------------------------------------------------
-- Aprobar un pase reportado
-- ---------------------------------------------------------------------------

reset role;
insert into public.pagos (id, gym_id, miembro_id, plan_id, monto, moneda, fecha_pago, metodo, comprobante_path) values
  ('00000000-0000-0000-0000-00000000a0f1', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0003',
   '00000000-0000-0000-0000-00000000a0d2', 5000, 'CRC', current_date, 'sinpe',
   '00000000-0000-0000-0000-0000000000a0/00000000-0000-0000-0000-0000000a0003/1.jpg');
set local role authenticated;

create temporary table aprobada as
  select public.aprobar_pago('00000000-0000-0000-0000-00000000a0f1') as id;

select is(
  (select inicio from public.membresias where id = (select id from aprobada)),
  current_date,
  'al aprobar un pase reportado tarde, empieza el día del pago'
);

reset role;
select is(
  (select count(*) from public.auditoria where accion = 'aprobar_pago'),
  1::bigint,
  'la aprobación queda en la auditoría'
);

select * from finish();
rollback;
