-- F1-17: exportar y eliminar datos personales. Criterio del plan: el atleta
-- descarga sus datos y puede pedir su eliminación.
begin;
create extension if not exists pgtap with schema extensions;

select plan(18);

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-00000000a001', 'ana@a.test'),
  ('00000000-0000-0000-0000-00000000a002', 'beto@a.test'),
  ('00000000-0000-0000-0000-00000000a004', 'admin@a.test'),
  ('00000000-0000-0000-0000-00000000b004', 'admin@b.test');

insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre, apellidos, telefono) values
  ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a001', '{atleta}', 'activo', 'Ana', 'Mora', '8888-0001'),
  ('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a002', '{atleta}', 'activo', 'Beto', 'Solís', null),
  ('00000000-0000-0000-0000-0000000a0004', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a004', '{admin}', 'activo', 'Admin', '', null),
  ('00000000-0000-0000-0000-0000000b0004', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b004', '{admin}', 'activo', 'Admin B', '', null);

insert into public.consentimientos (gym_id, miembro_id, tipo, version_documento) values
  ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0001', 'descargo', privado.version_vigente('descargo')),
  ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0001', 'datos_salud', privado.version_vigente('datos_salud'));
insert into public.fichas_salud (miembro_id, gym_id, alergias) values
  ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0', 'Penicilina');
insert into public.contactos_emergencia (gym_id, miembro_id, nombre, telefono) values
  ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0001', 'Papá de Ana', '8888-1111');

-- ---------------------------------------------------------------------------
-- Ana exporta sus datos y pide la eliminación
-- ---------------------------------------------------------------------------

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);

create temporary table exportado as
  select public.exportar_mis_datos('00000000-0000-0000-0000-0000000000a0') as datos;

select is(
  (select datos #>> '{cuenta,correo}' from exportado),
  'ana@a.test',
  'la exportación trae el correo de la cuenta'
);
select is(
  (select datos #>> '{perfil,telefono}' from exportado),
  '8888-0001',
  'trae los datos del perfil'
);
select is(
  (select datos #>> '{ficha_salud,alergias}' from exportado),
  'Penicilina',
  'trae la ficha de salud'
);
select is(
  (select jsonb_array_length(datos -> 'contactos_emergencia') + jsonb_array_length(datos -> 'consentimientos') from exportado),
  3,
  'trae los contactos y los consentimientos'
);
select results_eq(
  $$select tipo, estado, resuelta_en is not null from public.solicitudes_datos$$,
  $$values ('exportar', 'resuelta', true)$$,
  'la exportación queda registrada como resuelta'
);
select throws_ok(
  $$select public.exportar_mis_datos('00000000-0000-0000-0000-0000000000b0')$$,
  '42501', null, 'no exporta de un gym del que no es miembro'
);
select lives_ok(
  $$select public.pedir_eliminacion('00000000-0000-0000-0000-0000000000a0')$$,
  'pide la eliminación de sus datos'
);
select lives_ok(
  $$select public.pedir_eliminacion('00000000-0000-0000-0000-0000000000a0')$$,
  'pedirla dos veces no da error'
);
select is(
  (select count(*)::int from public.solicitudes_datos where tipo = 'eliminar' and estado = 'pendiente'),
  1,
  'queda una sola solicitud pendiente'
);
select throws_ok(
  $$select public.resolver_eliminacion((select id from public.solicitudes_datos where tipo = 'eliminar'), true)$$,
  '42501', null, 'el atleta no resuelve su propia solicitud'
);
select throws_ok(
  $$insert into public.solicitudes_datos (gym_id, miembro_id, tipo)
    values ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0002', 'eliminar')$$,
  '42501', null, 'nadie crea solicitudes directo, ni a nombre de otro'
);

reset role;

-- Beto no ve las solicitudes de Ana.
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a002","role":"authenticated"}', true);
select is_empty('select 1 from public.solicitudes_datos', 'otro atleta no ve las solicitudes ajenas');

-- El admin de otro gym tampoco, ni la resuelve.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000b004","role":"authenticated"}', true);
select throws_ok(
  $$select public.resolver_eliminacion('00000000-0000-0000-0000-000000000000', true)$$,
  '42501', null, 'el admin de otro gym no resuelve solicitudes ajenas'
);

-- ---------------------------------------------------------------------------
-- El admin del gym A aprueba
-- ---------------------------------------------------------------------------

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a004","role":"authenticated"}', true);

select throws_ok(
  $$select public.resolver_eliminacion((select id from public.solicitudes_datos where tipo = 'eliminar'), false, '')$$,
  '22023', null, 'rechazar exige un motivo'
);
select lives_ok(
  $$select public.resolver_eliminacion((select id from public.solicitudes_datos where tipo = 'eliminar'), true)$$,
  'el admin aprueba la eliminación'
);

reset role;

select results_eq(
  $$select nombre, apellidos, telefono, estado from public.miembros where id = '00000000-0000-0000-0000-0000000a0001'$$,
  $$values ('', '', null::text, 'inactivo')$$,
  'se borran los datos personales y la cuenta queda inactiva'
);
select is(
  (select count(*)::int from public.fichas_salud where miembro_id = '00000000-0000-0000-0000-0000000a0001')
    + (select count(*)::int from public.contactos_emergencia where miembro_id = '00000000-0000-0000-0000-0000000a0001'),
  0,
  'se borran la ficha de salud y los contactos'
);
select results_eq(
  $$select tipo, revocado_en is null from public.consentimientos
    where miembro_id = '00000000-0000-0000-0000-0000000a0001' order by tipo$$,
  $$values ('datos_salud', false), ('descargo', true)$$,
  'la constancia de los consentimientos se conserva; el de salud queda revocado'
);

select * from finish();
rollback;
