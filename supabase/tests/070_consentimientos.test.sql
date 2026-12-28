-- F1-08: consentimientos. Criterio del plan: queda registrado quién aceptó y
-- cuándo. Además: solo se acepta la versión vigente, revocar no borra el
-- registro, y sin el permiso de datos de salud no hay ficha de salud.
begin;
create extension if not exists pgtap with schema extensions;

select plan(17);

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-00000000a001', 'atleta1@a.test'),
  ('00000000-0000-0000-0000-00000000a002', 'atleta2@a.test'),
  ('00000000-0000-0000-0000-00000000a004', 'admin@a.test'),
  ('00000000-0000-0000-0000-00000000b001', 'atleta@b.test');

insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b');

insert into public.miembros (id, gym_id, usuario_id, roles, estado) values
  ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a001', '{atleta}', 'pendiente'),
  ('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a002', '{atleta}', 'activo'),
  ('00000000-0000-0000-0000-0000000a0004', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a004', '{admin}', 'activo'),
  ('00000000-0000-0000-0000-0000000b0001', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b001', '{atleta}', 'activo');

-- ---------------------------------------------------------------------------
-- Atleta 1
-- ---------------------------------------------------------------------------

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);

select throws_ok(
  $$insert into public.fichas_salud (miembro_id, gym_id, alergias)
    values ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0', 'Polen')$$,
  '42501', null, 'sin el permiso de datos de salud no se crea la ficha'
);
select throws_ok(
  $$select public.aceptar_consentimiento('00000000-0000-0000-0000-0000000000a0', 'descargo', '2020-01-01')$$,
  '22023', null, 'una versión vieja del texto no se acepta'
);
select lives_ok(
  $$select public.aceptar_consentimiento('00000000-0000-0000-0000-0000000000a0', 'descargo', privado.version_vigente('descargo'))$$,
  'un atleta pendiente acepta el descargo vigente'
);
select lives_ok(
  $$select public.aceptar_consentimiento('00000000-0000-0000-0000-0000000000a0', 'descargo', privado.version_vigente('descargo'))$$,
  'aceptar dos veces no da error'
);
select results_eq(
  $$select miembro_id, tipo, version_documento, aceptado_en is not null, revocado_en is null
    from public.consentimientos where tipo = 'descargo'$$,
  $$values ('00000000-0000-0000-0000-0000000a0001'::uuid, 'descargo', privado.version_vigente('descargo'), true, true)$$,
  'queda una sola fila con quién aceptó, qué versión y cuándo'
);
select throws_ok(
  $$select public.aceptar_consentimiento('00000000-0000-0000-0000-0000000000b0', 'descargo', privado.version_vigente('descargo'))$$,
  '42501', null, 'no acepta en un gym del que no es miembro'
);
select throws_ok(
  $$insert into public.consentimientos (gym_id, miembro_id, tipo, version_documento)
    values ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0002', 'descargo', '2026-12-28')$$,
  '42501', null, 'nadie escribe consentimientos directo, ni a nombre de otro'
);
select throws_ok(
  $$update public.consentimientos set aceptado_en = '2020-01-01'$$,
  '42501', null, 'la fecha de aceptación no se cambia'
);

select lives_ok(
  $$select public.aceptar_consentimiento('00000000-0000-0000-0000-0000000000a0', 'datos_salud', privado.version_vigente('datos_salud'))$$,
  'acepta el permiso de datos de salud'
);
select lives_ok(
  $$insert into public.fichas_salud (miembro_id, gym_id, alergias)
    values ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0', 'Polen')$$,
  'con el permiso sí crea su ficha'
);
select throws_ok(
  $$select public.revocar_consentimiento('00000000-0000-0000-0000-0000000000a0', 'descargo')$$,
  '22023', null, 'el descargo no se revoca'
);
select lives_ok(
  $$select public.revocar_consentimiento('00000000-0000-0000-0000-0000000000a0', 'datos_salud')$$,
  'revoca el permiso de datos de salud'
);
select is(
  (select count(*)::int from public.consentimientos where tipo = 'datos_salud' and revocado_en is not null),
  1,
  'revocar no borra el registro: le pone fecha'
);
select is_empty('select 1 from public.fichas_salud', 'al revocar el permiso se borra su ficha de salud');

reset role;

select results_eq(
  $$select accion from public.auditoria
    where actor_id = '00000000-0000-0000-0000-0000000a0001'
      and accion in ('aceptar_descargo', 'aceptar_datos_salud', 'revocar_datos_salud', 'borrar_ficha_salud')
    order by id$$,
  $$values ('aceptar_descargo'), ('aceptar_datos_salud'), ('revocar_datos_salud'), ('borrar_ficha_salud')$$,
  'aceptar, revocar y borrar la ficha quedan en la auditoría'
);

-- ---------------------------------------------------------------------------
-- Otro atleta y admin
-- ---------------------------------------------------------------------------

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a002","role":"authenticated"}', true);
select is_empty('select 1 from public.consentimientos', 'un atleta no ve los consentimientos de otro');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a004","role":"authenticated"}', true);
select is(
  (select count(*)::int from public.consentimientos),
  2,
  'el admin ve los consentimientos de su gym'
);

reset role;

select * from finish();
rollback;
