-- F2-08: el estado de la membresía cambia solo al llegar la fecha.
-- F2-12: congelar extiende la vigencia por los días congelados, con tope al año.
begin;
create extension if not exists pgtap with schema extensions;

select plan(24);

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-00000000a001', 'ana@a.test'),
  ('00000000-0000-0000-0000-00000000a002', 'beto@a.test'),
  ('00000000-0000-0000-0000-00000000a003', 'carla@a.test'),
  ('00000000-0000-0000-0000-00000000a004', 'dani@a.test'),
  ('00000000-0000-0000-0000-00000000a005', 'eva@a.test'),
  ('00000000-0000-0000-0000-00000000a006', 'fer@a.test'),
  ('00000000-0000-0000-0000-00000000a008', 'coach@a.test'),
  ('00000000-0000-0000-0000-00000000a009', 'admin@a.test'),
  ('00000000-0000-0000-0000-00000000b009', 'admin@b.test');

insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre) values
  ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a001', '{atleta}', 'activo', 'Ana'),
  ('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a002', '{atleta}', 'activo', 'Beto'),
  ('00000000-0000-0000-0000-0000000a0003', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a003', '{atleta}', 'activo', 'Carla'),
  ('00000000-0000-0000-0000-0000000a0004', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a004', '{atleta}', 'activo', 'Dani'),
  ('00000000-0000-0000-0000-0000000a0005', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a005', '{atleta}', 'activo', 'Eva'),
  ('00000000-0000-0000-0000-0000000a0006', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a006', '{atleta}', 'activo', 'Fer'),
  ('00000000-0000-0000-0000-0000000a0008', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a008', '{coach}', 'activo', 'Coach'),
  ('00000000-0000-0000-0000-0000000a0009', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a009', '{admin}', 'activo', 'Admin'),
  ('00000000-0000-0000-0000-0000000b0009', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b009', '{admin}', 'activo', 'Admin B');

-- Planes en días, para que las fechas no dependan del largo de cada mes.
insert into public.planes (id, gym_id, nombre, precio, tipo_limite, vigencia, vigencia_unidad) values
  ('00000000-0000-0000-0000-00000000a0d1', '00000000-0000-0000-0000-0000000000a0', 'Treinta', 35000, 'ilimitado', 30, 'dias'),
  ('00000000-0000-0000-0000-00000000a0d2', '00000000-0000-0000-0000-0000000000a0', 'Largo', 90000, 'ilimitado', 120, 'dias');

insert into public.membresias (id, gym_id, miembro_id, plan_id, inicio) values
  -- Ana: le quedan 20 días.
  ('00000000-0000-0000-0000-00000000a0e1', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-00000000a0d1', current_date - 10),
  -- Beto: vence mañana (le quedan 2 días contando hoy).
  ('00000000-0000-0000-0000-00000000a0e2', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-00000000a0d1', current_date - 28),
  -- Carla: venció hace 11 días.
  ('00000000-0000-0000-0000-00000000a0e3', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0003', '00000000-0000-0000-0000-00000000a0d1', current_date - 40),
  -- Eva: vence mañana, pero ya pagó la renovación.
  ('00000000-0000-0000-0000-00000000a0e5', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0005', '00000000-0000-0000-0000-00000000a0d1', current_date - 28),
  ('00000000-0000-0000-0000-00000000a0e6', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0005', '00000000-0000-0000-0000-00000000a0d1', current_date + 2),
  -- Fer: una membresía larga en 2030 y su renovación, para probar el tope del año.
  ('00000000-0000-0000-0000-00000000a0e7', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0006', '00000000-0000-0000-0000-00000000a0d2', '2030-03-01'),
  ('00000000-0000-0000-0000-00000000a0e8', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0006', '00000000-0000-0000-0000-00000000a0d1', '2030-06-29');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a009","role":"authenticated"}', true);

-- ---------------------------------------------------------------------------
-- F2-08: estados
-- ---------------------------------------------------------------------------

select is(
  (select string_agg(m.nombre || ':' || e.estado, ', ' order by m.nombre)
   from public.estado_membresias('00000000-0000-0000-0000-0000000000a0') e
   join public.miembros m on m.id = e.miembro_id
   where m.nombre in ('Ana', 'Beto', 'Carla', 'Dani', 'Eva')),
  'Ana:activa, Beto:por_vencer, Carla:vencida, Dani:sin_plan, Eva:activa',
  'cada estado sale de las fechas de hoy'
);
select is(
  (select dias_restantes from public.estado_membresias('00000000-0000-0000-0000-0000000000a0')
   where miembro_id = '00000000-0000-0000-0000-0000000a0002'),
  2,
  'por vencer cuenta los días que quedan, incluido hoy'
);
select is(
  (select vencio_el from public.estado_membresias('00000000-0000-0000-0000-0000000000a0')
   where miembro_id = '00000000-0000-0000-0000-0000000a0003'),
  current_date - 11,
  'una vencida dice cuándo venció'
);
select is(
  (select renovacion_inicio from public.estado_membresias('00000000-0000-0000-0000-0000000000a0')
   where miembro_id = '00000000-0000-0000-0000-0000000a0005'),
  current_date + 2,
  'con la renovación pagada no está por vencer'
);

reset role;
update public.gyms set configuracion = configuracion || '{"aviso_vencimiento_dias": 1}' where id = '00000000-0000-0000-0000-0000000000a0';
select throws_ok(
  $$ update public.gyms set configuracion = configuracion || '{"aviso_vencimiento_dias": 2.5}' where id = '00000000-0000-0000-0000-0000000000a0' $$,
  '23514', null,
  'los días de aviso son un entero entre 1 y 14'
);
set local role authenticated;
select is(
  (select estado from public.estado_membresias('00000000-0000-0000-0000-0000000000a0')
   where miembro_id = '00000000-0000-0000-0000-0000000a0002'),
  'activa',
  'con aviso de 1 día, a Beto todavía no le avisa'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select is(
  (select count(*) from public.estado_membresias('00000000-0000-0000-0000-0000000000a0')),
  1::bigint,
  'el atleta solo ve su estado'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a008","role":"authenticated"}', true);
select is(
  (select count(*) from public.estado_membresias('00000000-0000-0000-0000-0000000000a0')),
  8::bigint,
  'el coach ve el estado de todo el gym (sin precios)'
);
select throws_ok(
  $$ select public.congelar_membresia('00000000-0000-0000-0000-00000000a0e1', current_date, 5, 'vacaciones') $$,
  '42501', null,
  'el coach no congela membresías'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000b009","role":"authenticated"}', true);
select throws_ok(
  $$ select * from public.estado_membresias('00000000-0000-0000-0000-0000000000a0') $$,
  '42501', null,
  'otro gym no ve estados'
);

-- ---------------------------------------------------------------------------
-- F2-12: congelar extiende la vigencia
-- ---------------------------------------------------------------------------

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a009","role":"authenticated"}', true);

do $$ begin perform public.congelar_membresia('00000000-0000-0000-0000-00000000a0e1', current_date, 10, 'vacaciones'); end $$;
select is(
  (select fin from public.membresias where id = '00000000-0000-0000-0000-00000000a0e1'),
  current_date + 29,
  'congelar 10 días extiende la vigencia 10 días'
);
select results_eq(
  $$ select estado, congelada_hasta from public.estado_membresias('00000000-0000-0000-0000-0000000000a0')
     where miembro_id = '00000000-0000-0000-0000-0000000a0001' $$,
  $$ values ('congelada'::text, current_date + 9) $$,
  'mientras dura, la membresía está congelada'
);
select throws_ok(
  $$ select public.anular_congelamiento((select id from public.congelamientos where membresia_id = '00000000-0000-0000-0000-00000000a0e1')) $$,
  '22023', null,
  'un congelamiento que ya empezó no se anula'
);

-- Eva: la renovación se corre los mismos días.
do $$ begin perform public.congelar_membresia('00000000-0000-0000-0000-00000000a0e5', current_date, 5, 'lesion'); end $$;
select results_eq(
  $$ select inicio, fin from public.membresias where miembro_id = '00000000-0000-0000-0000-0000000a0005' order by inicio $$,
  $$ values (current_date - 28, current_date + 6), (current_date + 7, current_date + 36) $$,
  'la renovación pagada se corre para no cruzarse'
);

-- Fer (2030): el tope de 30 días al año.
do $$ begin perform public.congelar_membresia('00000000-0000-0000-0000-00000000a0e7', '2030-04-01', 10, 'vacaciones'); end $$;
select throws_ok(
  $$ select public.congelar_membresia('00000000-0000-0000-0000-00000000a0e7', '2030-05-01', 21, 'lesion') $$,
  '22023', null,
  'no se pasa del tope de 30 días al año'
);
create temporary table segundo as
  select public.congelar_membresia('00000000-0000-0000-0000-00000000a0e7', '2030-05-01', 20, 'lesion', 'Esguince') as id;
select is(
  public.dias_congelables('00000000-0000-0000-0000-0000000a0006', '2030-01-01'),
  0,
  'con 30 días usados ya no le quedan en 2030'
);
select is(
  public.dias_congelables('00000000-0000-0000-0000-0000000a0006', '2031-01-01'),
  30,
  'el tope vuelve a empezar el año siguiente'
);
select results_eq(
  $$ select inicio, fin from public.membresias where miembro_id = '00000000-0000-0000-0000-0000000a0006' order by inicio $$,
  $$ values (date '2030-03-01', date '2030-07-28'), (date '2030-07-29', date '2030-08-27') $$,
  'la membresía se extiende 30 días y la renovación se corre igual'
);
select throws_ok(
  $$ select public.congelar_membresia('00000000-0000-0000-0000-00000000a0e8', '2030-08-01', 1, 'vacaciones') $$,
  '22023', null,
  'el tope cuenta por atleta, no por membresía'
);
select throws_ok(
  $$ select public.congelar_membresia('00000000-0000-0000-0000-00000000a0e7', '2030-12-01', 1, 'vacaciones') $$,
  '22023', null,
  'el congelamiento empieza dentro de la membresía'
);

-- Anular el que todavía no empieza devuelve las fechas.
select lives_ok(
  $$ select public.anular_congelamiento((select id from segundo)) $$,
  'el admin anula un congelamiento futuro'
);
select results_eq(
  $$ select inicio, fin from public.membresias where miembro_id = '00000000-0000-0000-0000-0000000a0006' order by inicio $$,
  $$ values (date '2030-03-01', date '2030-07-08'), (date '2030-07-09', date '2030-08-07') $$,
  'y las fechas vuelven a como estaban'
);

-- Quién ve los congelamientos
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select is(
  (select count(*) from public.congelamientos),
  1::bigint,
  'el atleta ve sus congelamientos'
);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a008","role":"authenticated"}', true);
select is(
  (select count(*) from public.congelamientos),
  0::bigint,
  'el coach no ve los congelamientos'
);

select * from finish();
rollback;
