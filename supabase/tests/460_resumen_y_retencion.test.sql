-- F6-01 y F6-03: el resumen del mes (solo el admin) y los atletas que dejaron
-- de venir (el staff).
--
-- Ana vino en noviembre y no ha vuelto; Nora nunca vino y tiene la cuenta
-- desde hace un mes (pero ya reservó para mañana); Fito vino hace dos días;
-- Teo se unió hoy; Ugo no tiene plan. Solo Ana y Nora dejaron de venir.
begin;
create extension if not exists pgtap with schema extensions;

select plan(15);

insert into auth.users (id, email)
select ('00000000-0000-0000-0000-00000000' || n)::uuid, n || '@a.test'
from unnest(array['a001', 'a002', 'a003', 'a004', 'a005', 'a098', 'a099', 'b001']) as n;

insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre, creado_en)
select ('00000000-0000-0000-0000-0000000' || x.n)::uuid, x.gym::uuid, ('00000000-0000-0000-0000-00000000' || x.u)::uuid,
       x.roles::text[], 'activo', x.nombre, now() - x.antiguedad
from (values
  ('a0001', 'a001', '00000000-0000-0000-0000-0000000000a0', '{atleta}', 'Ana', interval '90 days'),
  ('a0002', 'a002', '00000000-0000-0000-0000-0000000000a0', '{atleta}', 'Fito', interval '90 days'),
  ('a0003', 'a003', '00000000-0000-0000-0000-0000000000a0', '{atleta}', 'Nora', interval '30 days'),
  ('a0004', 'a004', '00000000-0000-0000-0000-0000000000a0', '{atleta}', 'Teo', interval '0 days'),
  ('a0005', 'a005', '00000000-0000-0000-0000-0000000000a0', '{atleta}', 'Ugo', interval '30 days'),
  ('a0098', 'a098', '00000000-0000-0000-0000-0000000000a0', '{coach}', 'Coach', interval '90 days'),
  ('a0099', 'a099', '00000000-0000-0000-0000-0000000000a0', '{admin}', 'Admin', interval '90 days'),
  ('b0001', 'b001', '00000000-0000-0000-0000-0000000000b0', '{admin}', 'Beto', interval '90 days')
) as x(n, u, gym, roles, nombre, antiguedad);

insert into public.tipos_clase (id, gym_id, nombre) values
  ('00000000-0000-0000-0000-00000000a0c1', '00000000-0000-0000-0000-0000000000a0', 'CrossFit'),
  ('00000000-0000-0000-0000-00000000a0c2', '00000000-0000-0000-0000-0000000000a0', 'Halterofilia');

insert into public.planes (id, gym_id, nombre, precio, tipo_limite, vigencia, vigencia_unidad) values
  ('00000000-0000-0000-0000-00000000a0d1', '00000000-0000-0000-0000-0000000000a0', 'Mensual', 30000, 'ilimitado', 60, 'dias');

-- Todos menos Ugo tienen un plan vigente.
insert into public.membresias (id, gym_id, miembro_id, plan_id, inicio)
select ('00000000-0000-0000-0000-000000a0e00' || n)::uuid, '00000000-0000-0000-0000-0000000000a0',
       ('00000000-0000-0000-0000-0000000a000' || n)::uuid, '00000000-0000-0000-0000-00000000a0d1',
       privado.hoy('00000000-0000-0000-0000-0000000000a0') - 25
from unnest(array['1', '2', '3', '4']) as n;

-- Noviembre: dos CrossFit de las 6 (el 10 y el 17), una Halterofilia de las
-- 5 de la tarde y una clase cancelada, que no cuenta. Además, una clase de
-- hace dos días y otra de mañana.
insert into public.sesiones (id, gym_id, tipo_clase_id, fecha_local, inicia_en, termina_en, cupo, estado, motivo_cancelacion, cancelada_en)
select ('00000000-0000-0000-0000-00000000a0f' || x.n)::uuid, '00000000-0000-0000-0000-0000000000a0', x.tipo::uuid,
       x.inicio::date, x.inicio at time zone 'America/Costa_Rica',
       (x.inicio + interval '1 hour') at time zone 'America/Costa_Rica', x.cupo, x.estado,
       case when x.estado = 'cancelada' then 'Lluvia' end, case when x.estado = 'cancelada' then now() end
from (values
  ('1', '00000000-0000-0000-0000-00000000a0c1', timestamp '2026-11-10 06:00', 10, 'programada'),
  ('2', '00000000-0000-0000-0000-00000000a0c1', timestamp '2026-11-17 06:00', 10, 'programada'),
  ('3', '00000000-0000-0000-0000-00000000a0c2', timestamp '2026-11-17 17:00', 5, 'programada'),
  ('4', '00000000-0000-0000-0000-00000000a0c1', timestamp '2026-11-20 06:00', 10, 'cancelada'),
  ('5', '00000000-0000-0000-0000-00000000a0c1',
   (privado.hoy('00000000-0000-0000-0000-0000000000a0') - 2) + time '06:00', 10, 'programada'),
  ('6', '00000000-0000-0000-0000-00000000a0c1',
   (privado.hoy('00000000-0000-0000-0000-0000000000a0') + 1) + time '06:00', 10, 'programada')
) as x(n, tipo, inicio, cupo, estado);

insert into public.reservas (gym_id, sesion_id, miembro_id, membresia_id, fecha_local, estado, cancelada_en)
select s.gym_id, s.id, ('00000000-0000-0000-0000-0000000a000' || x.m)::uuid,
       ('00000000-0000-0000-0000-000000a0e00' || x.m)::uuid, s.fecha_local, x.estado,
       case when x.estado = 'cancelada' then now() end
from (values
  ('1', '1', 'asistio'), ('1', '2', 'asistio'),
  ('2', '1', 'no_show'),
  ('3', '2', 'asistio'),
  ('4', '3', 'cancelada'),
  ('5', '2', 'asistio'),
  ('6', '3', 'reservada')
) as x(s, m, estado)
join public.sesiones s on s.id = ('00000000-0000-0000-0000-00000000a0f' || x.s)::uuid;

-- Pagos de noviembre: dos en colones y uno en dólares aprobados; uno pendiente
-- y uno de octubre, que no cuentan.
insert into public.pagos (gym_id, miembro_id, plan_id, membresia_id, monto, moneda, fecha_pago, metodo, estado, revisado_en)
select '00000000-0000-0000-0000-0000000000a0', ('00000000-0000-0000-0000-0000000a000' || x.m)::uuid,
       '00000000-0000-0000-0000-00000000a0d1',
       case when x.estado = 'aprobado' then ('00000000-0000-0000-0000-000000a0e00' || x.m)::uuid end,
       x.monto, x.moneda, x.fecha::date, 'efectivo', x.estado,
       case when x.estado = 'aprobado' then now() end
from (values
  ('1', 30000, 'CRC', '2026-11-05', 'aprobado'),
  ('2', 25000, 'CRC', '2026-11-20', 'aprobado'),
  ('2', 50, 'USD', '2026-11-21', 'aprobado'),
  ('3', 30000, 'CRC', '2026-11-22', 'pendiente'),
  ('1', 30000, 'CRC', '2026-10-31', 'aprobado')
) as x(m, monto, moneda, fecha, estado);

set local role anon;
select throws_ok(
  $$ select * from public.atletas_sin_venir('00000000-0000-0000-0000-0000000000a0') $$,
  '42501', null, 'sin sesión no se ve quién dejó de venir'
);

-- El atleta no ve la lista.
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a002","role":"authenticated"}', true);
select throws_ok(
  $$ select * from public.atletas_sin_venir('00000000-0000-0000-0000-0000000000a0') $$,
  'P0001', 'Solo el staff del gym ve quién dejó de venir', 'el atleta no ve quién dejó de venir'
);

-- El coach sí.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a098","role":"authenticated"}', true);
select is(
  (select string_agg(nombre, ',') from public.atletas_sin_venir('00000000-0000-0000-0000-0000000000a0')),
  'Nora,Ana',
  'dejaron de venir Nora (nunca vino) y Ana; no Fito, ni Teo (nuevo), ni Ugo (sin plan)'
);
select is(
  (select ultima_asistencia from public.atletas_sin_venir('00000000-0000-0000-0000-0000000000a0') where nombre = 'Ana'),
  date '2026-11-10', 'de Ana se da la última clase a la que vino'
);
select is(
  (select proxima_reserva from public.atletas_sin_venir('00000000-0000-0000-0000-0000000000a0') where nombre = 'Nora'),
  privado.hoy('00000000-0000-0000-0000-0000000000a0') + 1, 'de Nora, la clase que ya reservó'
);
select is(
  (select dias_sin_venir from public.atletas_sin_venir('00000000-0000-0000-0000-0000000000a0') where nombre = 'Nora'),
  30, 'a quien nunca vino se le cuenta desde que creó la cuenta'
);
select is(
  (select string_agg(nombre, ',') from public.atletas_sin_venir('00000000-0000-0000-0000-0000000000a0', 31)),
  'Ana', 'con 31 días ya no sale Nora, que tiene la cuenta hace 30'
);
select throws_ok(
  $$ select * from public.atletas_sin_venir('00000000-0000-0000-0000-0000000000a0', 3) $$,
  'P0001', 'Los días van de 7 a 90', 'los días van de 7 a 90'
);

-- El resumen es solo del admin.
select throws_ok(
  $$ select public.resumen_mes('00000000-0000-0000-0000-0000000000a0', '2026-11-15') $$,
  'P0001', 'Solo el admin del gym ve el resumen', 'el coach no ve el resumen'
);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000b001","role":"authenticated"}', true);
select throws_ok(
  $$ select public.resumen_mes('00000000-0000-0000-0000-0000000000a0', '2026-11-15') $$,
  'P0001', 'Solo el admin del gym ve el resumen', 'el admin de otro gym tampoco'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a099","role":"authenticated"}', true);

select is(
  public.resumen_mes('00000000-0000-0000-0000-0000000000a0', '2026-11-15') -> 'clases',
  '{"clases": 3, "cupos": 25, "ocupados": 4, "asistieron": 3, "no_shows": 1}'::jsonb,
  'tres clases dadas en noviembre (la cancelada no cuenta), con 4 de 25 lugares ocupados'
);
select is(
  public.resumen_mes('00000000-0000-0000-0000-0000000000a0', '2026-11-15') -> 'por_clase',
  '[{"tipo": "CrossFit", "hora": "06:00", "clases": 2, "cupos": 20, "ocupados": 3},
    {"tipo": "Halterofilia", "hora": "17:00", "clases": 1, "cupos": 5, "ocupados": 1}]'::jsonb,
  'la ocupación por clase: tipo y hora'
);
select is(
  public.resumen_mes('00000000-0000-0000-0000-0000000000a0', '2026-11-15') -> 'ingresos',
  '[{"moneda": "CRC", "total": 55000, "pagos": 2}, {"moneda": "USD", "total": 50, "pagos": 1}]'::jsonb,
  'los ingresos aprobados del mes, por moneda (sin el pendiente ni el de octubre)'
);
select is(
  public.resumen_mes('00000000-0000-0000-0000-0000000000a0', '2026-11-15') -> 'planes',
  '{"activos": 4, "por_vencer": 0, "vencieron": 0}'::jsonb,
  'cuatro atletas con plan vigente'
);
select is((public.resumen_mes('00000000-0000-0000-0000-0000000000a0', '2026-11-15') ->> 'sin_venir')::int, 2, 'y dos dejaron de venir');

select * from finish();
rollback;
