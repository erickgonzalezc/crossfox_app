-- F6-10: retención por cohorte. Solo el admin; cuenta por mes de entrada
-- cuántos siguen con una membresía en cada mes siguiente.
--
-- Septiembre 2026: Ana (septiembre y octubre) y Beto (del 15 de septiembre al
-- 14 de noviembre). Octubre: Carla (5 de octubre al 4 de noviembre) y Dani, que
-- tuvo una membresía de septiembre que se canceló (no cuenta) y otra del 10 de
-- octubre al 9 de noviembre. Eva solo compró un pase de visita: no entra.
-- Rita, de otro gym, tampoco.
begin;
create extension if not exists pgtap with schema extensions;

select plan(9);

insert into auth.users (id, email)
select ('00000000-0000-0000-0000-00000000' || n)::uuid, n || '@a.test'
from unnest(array['a001', 'a002', 'a003', 'a004', 'a005', 'a098', 'a099', 'b001']) as n;

insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre)
select ('00000000-0000-0000-0000-0000000' || x.n)::uuid, x.gym::uuid, ('00000000-0000-0000-0000-00000000' || x.u)::uuid,
       x.roles::text[], x.estado, x.nombre
from (values
  ('a0001', 'a001', '00000000-0000-0000-0000-0000000000a0', '{atleta}', 'inactivo', 'Ana'),
  ('a0002', 'a002', '00000000-0000-0000-0000-0000000000a0', '{atleta}', 'activo', 'Beto'),
  ('a0003', 'a003', '00000000-0000-0000-0000-0000000000a0', '{atleta}', 'activo', 'Carla'),
  ('a0004', 'a004', '00000000-0000-0000-0000-0000000000a0', '{atleta}', 'activo', 'Dani'),
  ('a0005', 'a005', '00000000-0000-0000-0000-0000000000a0', '{atleta}', 'activo', 'Eva'),
  ('a0098', 'a098', '00000000-0000-0000-0000-0000000000a0', '{coach}', 'activo', 'Coach'),
  ('a0099', 'a099', '00000000-0000-0000-0000-0000000000a0', '{admin}', 'activo', 'Admin'),
  ('b0001', 'b001', '00000000-0000-0000-0000-0000000000b0', '{atleta}', 'activo', 'Rita')
) as x(n, u, gym, roles, estado, nombre);

insert into public.planes (id, gym_id, nombre, precio, tipo_limite, clases_paquete, vigencia, vigencia_unidad, es_pase) values
  ('00000000-0000-0000-0000-00000000a0d1', '00000000-0000-0000-0000-0000000000a0', 'Mensual', 30000, 'ilimitado', null, 30, 'dias', false),
  ('00000000-0000-0000-0000-00000000a0d2', '00000000-0000-0000-0000-0000000000a0', 'Pase', 5000, 'paquete', 1, 1, 'dias', true),
  ('00000000-0000-0000-0000-00000000b0d1', '00000000-0000-0000-0000-0000000000b0', 'Mensual', 30000, 'ilimitado', null, 30, 'dias', false);

insert into public.membresias (gym_id, miembro_id, plan_id, inicio, fin, estado, cancelada_en)
select x.gym::uuid, ('00000000-0000-0000-0000-0000000' || x.m)::uuid, x.plan::uuid, x.inicio::date, x.fin::date, x.estado,
       case when x.estado = 'cancelada' then now() end
from (values
  ('00000000-0000-0000-0000-0000000000a0', 'a0001', '00000000-0000-0000-0000-00000000a0d1', '2026-09-01', '2026-09-30', 'vigente'),
  ('00000000-0000-0000-0000-0000000000a0', 'a0001', '00000000-0000-0000-0000-00000000a0d1', '2026-10-01', '2026-10-31', 'vigente'),
  ('00000000-0000-0000-0000-0000000000a0', 'a0002', '00000000-0000-0000-0000-00000000a0d1', '2026-09-15', '2026-11-14', 'vigente'),
  ('00000000-0000-0000-0000-0000000000a0', 'a0003', '00000000-0000-0000-0000-00000000a0d1', '2026-10-05', '2026-11-04', 'vigente'),
  ('00000000-0000-0000-0000-0000000000a0', 'a0004', '00000000-0000-0000-0000-00000000a0d1', '2026-09-01', '2026-09-30', 'cancelada'),
  ('00000000-0000-0000-0000-0000000000a0', 'a0004', '00000000-0000-0000-0000-00000000a0d1', '2026-10-10', '2026-11-09', 'vigente'),
  ('00000000-0000-0000-0000-0000000000a0', 'a0005', '00000000-0000-0000-0000-00000000a0d2', '2026-09-03', '2026-09-03', 'vigente'),
  ('00000000-0000-0000-0000-0000000000b0', 'b0001', '00000000-0000-0000-0000-00000000b0d1', '2026-09-01', '2026-09-30', 'vigente')
) as x(gym, m, plan, inicio, fin, estado);

-- Una cohorte, del mes 0 al que se pida, como texto: "atletas:activos" por mes.
create function pg_temp.curva(p_cohorte date, p_hasta int) returns text language sql as $$
  select string_agg(atletas || ':' || activos, ' ' order by mes)
  from public.retencion_cohortes('00000000-0000-0000-0000-0000000000a0', 24)
  where cohorte = p_cohorte and mes <= p_hasta;
$$;
grant execute on function pg_temp.curva(date, int) to authenticated;

set local role anon;
select throws_ok(
  $$ select * from public.retencion_cohortes('00000000-0000-0000-0000-0000000000a0') $$,
  '42501', null, 'sin sesión no se ve la retención'
);

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a002","role":"authenticated"}', true);
select throws_ok(
  $$ select * from public.retencion_cohortes('00000000-0000-0000-0000-0000000000a0') $$,
  'P0001', 'Solo el admin del gym ve la retención', 'el atleta no la ve'
);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a098","role":"authenticated"}', true);
select throws_ok(
  $$ select * from public.retencion_cohortes('00000000-0000-0000-0000-0000000000a0') $$,
  'P0001', 'Solo el admin del gym ve la retención', 'el coach tampoco'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a099","role":"authenticated"}', true);
select is(pg_temp.curva('2026-09-01', 3), '2:2 2:2 2:1 2:0',
  'septiembre: entran Ana y Beto, siguen los dos en octubre y solo Beto en noviembre');
select is(pg_temp.curva('2026-10-01', 2), '2:2 2:2 2:0',
  'octubre: Carla y Dani (la membresía cancelada de septiembre no cuenta), siguen en noviembre');
select is(
  (select string_agg(distinct cohorte::text, ',') from public.retencion_cohortes('00000000-0000-0000-0000-0000000000a0', 24)),
  '2026-09-01,2026-10-01', 'solo esas dos cohortes: ni el pase de Eva ni Rita, de otro gym'
);
select is(
  (select max(mes) from public.retencion_cohortes('00000000-0000-0000-0000-0000000000a0', 24) where cohorte = '2026-09-01'),
  (extract(year from age(date_trunc('month', privado.hoy('00000000-0000-0000-0000-0000000000a0')), date '2026-09-01')) * 12
   + extract(month from age(date_trunc('month', privado.hoy('00000000-0000-0000-0000-0000000000a0')), date '2026-09-01')))::int,
  'cada cohorte llega hasta el mes actual'
);
select is(
  (select count(*) from public.retencion_cohortes('00000000-0000-0000-0000-0000000000a0', 1) where cohorte = '2026-09-01')::int,
  0, 'con 1 mes solo sale la cohorte del mes actual'
);
select throws_ok(
  $$ select * from public.retencion_cohortes('00000000-0000-0000-0000-0000000000a0', 30) $$,
  'P0001', 'Los meses van de 1 a 24', 'los meses van de 1 a 24'
);

select * from finish();
rollback;
