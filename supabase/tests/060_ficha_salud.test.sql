-- F1-06: ficha de salud. Criterio del plan: solo el atleta, su coach y el
-- admin pueden leerla. Hasta que existan las clases (fase 3), ningún coach es
-- "su coach": el coach todavía no la lee.
begin;
create extension if not exists pgtap with schema extensions;

select plan(19);

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-00000000a001', 'atleta1@a.test'),
  ('00000000-0000-0000-0000-00000000a002', 'atleta2@a.test'),
  ('00000000-0000-0000-0000-00000000a003', 'coach@a.test'),
  ('00000000-0000-0000-0000-00000000a004', 'admin@a.test'),
  ('00000000-0000-0000-0000-00000000a005', 'inactivo@a.test'),
  ('00000000-0000-0000-0000-00000000b004', 'admin@b.test');

insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b');

insert into public.miembros (id, gym_id, usuario_id, roles, estado) values
  ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a001', '{atleta}', 'pendiente'),
  ('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a002', '{atleta}', 'activo'),
  ('00000000-0000-0000-0000-0000000a0003', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a003', '{coach,atleta}', 'activo'),
  ('00000000-0000-0000-0000-0000000a0004', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a004', '{admin}', 'activo'),
  ('00000000-0000-0000-0000-0000000a0005', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a005', '{atleta}', 'inactivo'),
  ('00000000-0000-0000-0000-0000000b0004', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b004', '{admin}', 'activo');

-- El atleta 1 aceptó el permiso de datos de salud vigente (F1-08).
insert into public.consentimientos (gym_id, miembro_id, tipo, version_documento) values
  ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0001', 'datos_salud', privado.version_vigente('datos_salud'));

-- Ficha que ya existe: la del atleta 2 y la del inactivo.
insert into public.fichas_salud (miembro_id, gym_id, lesiones) values
  ('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-0000000000a0', 'Rodilla derecha'),
  ('00000000-0000-0000-0000-0000000a0005', '00000000-0000-0000-0000-0000000000a0', 'Espalda');

-- ---------------------------------------------------------------------------
-- Atleta 1 (pendiente): crea y edita su ficha, no ve la de otros
-- ---------------------------------------------------------------------------

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);

select lives_ok(
  $$insert into public.fichas_salud (miembro_id, gym_id, alergias, alerta_coach)
    values ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0', 'Penicilina', 'Asma: trae inhalador')$$,
  'un atleta pendiente crea su ficha'
);
select isnt_empty(
  $$update public.fichas_salud set medicamentos = 'Salbutamol'
    where miembro_id = '00000000-0000-0000-0000-0000000a0001' returning miembro_id$$,
  'el atleta edita su ficha'
);
select results_eq(
  'select miembro_id from public.fichas_salud',
  $$values ('00000000-0000-0000-0000-0000000a0001'::uuid)$$,
  'el atleta solo ve su propia ficha'
);
select throws_ok(
  $$insert into public.fichas_salud (miembro_id, gym_id)
    values ('00000000-0000-0000-0000-0000000a0003', '00000000-0000-0000-0000-0000000000a0')$$,
  '42501', null, 'el atleta no crea la ficha de otro'
);
select is_empty(
  $$update public.fichas_salud set lesiones = 'Cambiada'
    where miembro_id = '00000000-0000-0000-0000-0000000a0002' returning miembro_id$$,
  'el atleta no edita la ficha de otro'
);
select throws_ok(
  $$update public.fichas_salud set miembro_id = '00000000-0000-0000-0000-0000000a0002'
    where miembro_id = '00000000-0000-0000-0000-0000000a0001'$$,
  '42501', null, 'el atleta no cambia de dueño su ficha'
);
select throws_ok(
  $$select * from public.leer_ficha_salud('00000000-0000-0000-0000-0000000a0002')$$,
  '42501', null, 'el atleta no lee la ficha de otro con la función'
);
select is_empty('select 1 from public.auditoria', 'el atleta no lee la auditoría');
select throws_ok(
  $$insert into public.auditoria (gym_id, accion) values ('00000000-0000-0000-0000-0000000000a0', 'falsa')$$,
  '42501', null, 'nadie escribe en la auditoría directo'
);

reset role;

-- ---------------------------------------------------------------------------
-- Coach: no lee la tabla, y sin clases todavía no es coach de nadie
-- ---------------------------------------------------------------------------

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a003","role":"authenticated"}', true);

select is_empty(
  $$select 1 from public.fichas_salud where miembro_id <> '00000000-0000-0000-0000-0000000a0003'$$,
  'el coach no lee fichas ajenas en la tabla'
);
select throws_ok(
  $$select * from public.leer_ficha_salud('00000000-0000-0000-0000-0000000a0002')$$,
  '42501', null, 'el coach no lee la ficha de quien no es su atleta'
);

reset role;

-- ---------------------------------------------------------------------------
-- Admin: lee con la función y la lectura queda en la auditoría
-- ---------------------------------------------------------------------------

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a004","role":"authenticated"}', true);

select is_empty(
  'select 1 from public.fichas_salud',
  'el admin tampoco lee la tabla directo'
);
select results_eq(
  $$select lesiones from public.leer_ficha_salud('00000000-0000-0000-0000-0000000a0002')$$,
  $$values ('Rodilla derecha')$$,
  'el admin lee la ficha de un atleta de su gym con la función'
);
select results_eq(
  $$select actor_id, registro_id from public.auditoria where accion = 'leer_ficha_salud'$$,
  $$values ('00000000-0000-0000-0000-0000000a0004'::uuid, '00000000-0000-0000-0000-0000000a0002'::uuid)$$,
  'la lectura queda en la auditoría con quién leyó y de quién'
);
select results_eq(
  $$select accion, actor_id from public.auditoria
    where registro_id = '00000000-0000-0000-0000-0000000a0001' order by id$$,
  $$values ('crear_ficha_salud', '00000000-0000-0000-0000-0000000a0001'::uuid),
           ('editar_ficha_salud', '00000000-0000-0000-0000-0000000a0001'::uuid)$$,
  'crear y editar la ficha quedan en la auditoría, a nombre del atleta'
);
select is(
  (select antes ->> 'medicamentos' || ' -> ' || (despues ->> 'medicamentos') from public.auditoria
   where registro_id = '00000000-0000-0000-0000-0000000a0001' and accion = 'editar_ficha_salud'),
  ' -> Salbutamol',
  'la auditoría guarda el antes y el después del cambio'
);

reset role;

-- ---------------------------------------------------------------------------
-- Admin de otro gym e inactivo
-- ---------------------------------------------------------------------------

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000b004","role":"authenticated"}', true);

select throws_ok(
  $$select * from public.leer_ficha_salud('00000000-0000-0000-0000-0000000a0002')$$,
  '42501', null, 'el admin de otro gym no lee la ficha'
);
select is_empty('select 1 from public.auditoria', 'el admin de otro gym no ve la auditoría ajena');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a005","role":"authenticated"}', true);
select is_empty('select 1 from public.fichas_salud', 'un miembro inactivo no ve ni su propia ficha');

reset role;

select * from finish();
rollback;
