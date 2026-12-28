-- F2-01: planes configurables. Criterio del plan: el admin crea un plan de cada
-- tipo (ilimitado, por semana, por paquete).
begin;
create extension if not exists pgtap with schema extensions;

select plan(22);

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-00000000a001', 'atleta@a.test'),
  ('00000000-0000-0000-0000-00000000a002', 'coach@a.test'),
  ('00000000-0000-0000-0000-00000000a003', 'admin@a.test'),
  ('00000000-0000-0000-0000-00000000b003', 'admin@b.test');

insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre) values
  ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a001', '{atleta}', 'pendiente', 'Atleta A'),
  ('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a002', '{coach}', 'activo', 'Coach A'),
  ('00000000-0000-0000-0000-0000000a0003', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a003', '{admin}', 'activo', 'Admin A'),
  ('00000000-0000-0000-0000-0000000b0003', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b003', '{admin}', 'activo', 'Admin B');

insert into public.tipos_clase (id, gym_id, nombre) values
  ('00000000-0000-0000-0000-00000000b0c1', '00000000-0000-0000-0000-0000000000b0', 'CrossFit B');

set local role authenticated;

-- ---------------------------------------------------------------------------
-- El admin crea un plan de cada tipo
-- ---------------------------------------------------------------------------

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a003","role":"authenticated"}', true);

select lives_ok(
  $$insert into public.planes (id, gym_id, nombre, precio, tipo_limite, vigencia_dias)
    values ('00000000-0000-0000-0000-00000000a0d1', '00000000-0000-0000-0000-0000000000a0', 'Ilimitado', 35000, 'ilimitado', 30)$$,
  'el admin crea un plan ilimitado'
);
select lives_ok(
  $$insert into public.planes (id, gym_id, nombre, precio, tipo_limite, clases_por_semana, vigencia_dias)
    values ('00000000-0000-0000-0000-00000000a0d2', '00000000-0000-0000-0000-0000000000a0', '3 por semana', 28000, 'por_semana', 3, 30)$$,
  'el admin crea un plan por semana'
);
select lives_ok(
  $$insert into public.planes (id, gym_id, nombre, precio, tipo_limite, clases_paquete, vigencia_dias)
    values ('00000000-0000-0000-0000-00000000a0d3', '00000000-0000-0000-0000-0000000000a0', 'Paquete de 10', 25000, 'paquete', 10, 60)$$,
  'el admin crea un plan por paquete'
);
select lives_ok(
  $$insert into public.planes (gym_id, nombre, precio, tipo_limite, clases_paquete, vigencia_dias)
    values ('00000000-0000-0000-0000-0000000000a0', 'Clase suelta', 5000, 'paquete', 1, 1)$$,
  'la clase suelta es un paquete de una clase'
);

-- Reglas de cada tipo de límite
select throws_ok(
  $$insert into public.planes (gym_id, nombre, precio, tipo_limite, vigencia_dias)
    values ('00000000-0000-0000-0000-0000000000a0', 'Sin número', 1000, 'por_semana', 30)$$,
  '23514', null,
  'un plan por semana necesita cuántas clases por semana'
);
select throws_ok(
  $$insert into public.planes (gym_id, nombre, precio, tipo_limite, clases_paquete, vigencia_dias)
    values ('00000000-0000-0000-0000-0000000000a0', 'Mezclado', 1000, 'ilimitado', 5, 30)$$,
  '23514', null,
  'un plan ilimitado no lleva número de clases'
);
select throws_ok(
  $$insert into public.planes (gym_id, nombre, precio, tipo_limite, vigencia_dias)
    values ('00000000-0000-0000-0000-0000000000a0', 'Negativo', -1, 'ilimitado', 30)$$,
  '23514', null,
  'el precio no puede ser negativo'
);
select throws_ok(
  $$insert into public.planes (gym_id, nombre, precio, tipo_limite, vigencia_dias)
    values ('00000000-0000-0000-0000-0000000000a0', ' ilimitado ', 1000, 'ilimitado', 30)$$,
  '23505', null,
  'dos planes activos no se llaman igual'
);

-- Tipos de clase permitidos
select lives_ok(
  $$insert into public.tipos_clase (id, gym_id, nombre) values
      ('00000000-0000-0000-0000-00000000a0c1', '00000000-0000-0000-0000-0000000000a0', 'CrossFit'),
      ('00000000-0000-0000-0000-00000000a0c2', '00000000-0000-0000-0000-0000000000a0', 'Personal')$$,
  'el admin crea tipos de clase'
);
select lives_ok(
  $$insert into public.planes_tipos_clase (gym_id, plan_id, tipo_clase_id)
    values ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0d2', '00000000-0000-0000-0000-00000000a0c1')$$,
  'el admin limita un plan a un tipo de clase'
);
select throws_ok(
  $$insert into public.planes_tipos_clase (gym_id, plan_id, tipo_clase_id)
    values ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0d2', '00000000-0000-0000-0000-00000000b0c1')$$,
  '23503', null,
  'un plan no puede permitir un tipo de clase de otro gym'
);

-- Editar y desactivar; nunca borrar
update public.planes set precio = 36000 where id = '00000000-0000-0000-0000-00000000a0d1';
update public.planes set activo = false where id = '00000000-0000-0000-0000-00000000a0d3';
select throws_ok(
  $$delete from public.planes where id = '00000000-0000-0000-0000-00000000a0d1'$$,
  '42501', null,
  'un plan no se borra: se desactiva'
);

select is(
  (select string_agg(accion, ', ' order by accion) from public.auditoria where tabla = 'planes'),
  'crear_plan, crear_plan, crear_plan, crear_plan, editar_plan, editar_plan',
  'crear y editar planes queda en la auditoría'
);

-- ---------------------------------------------------------------------------
-- Coach y atleta
-- ---------------------------------------------------------------------------

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a002","role":"authenticated"}', true);
select is(
  (select count(*) from public.planes),
  4::bigint,
  'el coach ve todos los planes, también los desactivados'
);
select throws_ok(
  $$insert into public.planes (gym_id, nombre, precio, tipo_limite, vigencia_dias)
    values ('00000000-0000-0000-0000-0000000000a0', 'Del coach', 1000, 'ilimitado', 30)$$,
  '42501', null,
  'el coach no crea planes'
);
update public.planes set precio = 1 where id = '00000000-0000-0000-0000-00000000a0d1';

-- La atleta está pendiente: necesita ver los planes para elegir y pagar.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select is(
  (select string_agg(nombre, ', ' order by nombre) from public.planes),
  '3 por semana, Clase suelta, Ilimitado',
  'el atleta pendiente ve solo los planes activos'
);
select is(
  (select count(*) from public.planes_tipos_clase),
  1::bigint,
  'y los tipos de clase que permiten'
);
select throws_ok(
  $$insert into public.planes (gym_id, nombre, precio, tipo_limite, vigencia_dias)
    values ('00000000-0000-0000-0000-0000000000a0', 'Del atleta', 1, 'ilimitado', 30)$$,
  '42501', null,
  'el atleta no crea planes'
);
select throws_ok(
  $$insert into public.tipos_clase (gym_id, nombre) values ('00000000-0000-0000-0000-0000000000a0', 'Inventada')$$,
  '42501', null,
  'el atleta no crea tipos de clase'
);
update public.planes set precio = 1 where id = '00000000-0000-0000-0000-00000000a0d1';

-- ---------------------------------------------------------------------------
-- Otro gym
-- ---------------------------------------------------------------------------

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000b003","role":"authenticated"}', true);
select throws_ok(
  $$insert into public.planes (gym_id, nombre, precio, tipo_limite, vigencia_dias)
    values ('00000000-0000-0000-0000-0000000000a0', 'Intruso', 1, 'ilimitado', 30)$$,
  '42501', null,
  'el admin de otro gym no crea planes en el gym A'
);
update public.planes set precio = 1 where id = '00000000-0000-0000-0000-00000000a0d1';

reset role;
select is(
  (select precio from public.planes where id = '00000000-0000-0000-0000-00000000a0d1'),
  36000::numeric,
  'solo el admin del gym cambió el precio (ni el coach, ni el atleta, ni otro gym)'
);
select is(
  (select activo from public.planes where id = '00000000-0000-0000-0000-00000000a0d3'),
  false,
  'el plan desactivado sigue en la base'
);

select * from finish();
rollback;
