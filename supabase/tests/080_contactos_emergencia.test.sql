-- F1-07: contactos de emergencia. Criterio del plan: no se completa el
-- perfil sin al menos un contacto. Además: cada quien maneja solo los suyos,
-- máximo 3, y el admin los lee.
begin;
create extension if not exists pgtap with schema extensions;

select plan(20);

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-00000000a001', 'atleta1@a.test'),
  ('00000000-0000-0000-0000-00000000a002', 'atleta2@a.test'),
  ('00000000-0000-0000-0000-00000000a003', 'coach@a.test'),
  ('00000000-0000-0000-0000-00000000a004', 'admin@a.test'),
  ('00000000-0000-0000-0000-00000000b004', 'admin@b.test');

insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre) values
  ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a001', '{atleta}', 'pendiente', 'Ana'),
  ('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a002', '{atleta}', 'activo', 'Beto'),
  ('00000000-0000-0000-0000-0000000a0003', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a003', '{coach}', 'activo', 'Coach'),
  ('00000000-0000-0000-0000-0000000a0004', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a004', '{admin}', 'activo', 'Admin'),
  ('00000000-0000-0000-0000-0000000b0004', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b004', '{admin}', 'activo', 'Admin B');

-- La atleta 1 ya aceptó el descargo y el permiso de salud, y tiene su ficha.
insert into public.consentimientos (gym_id, miembro_id, tipo, version_documento) values
  ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0001', 'descargo', privado.version_vigente('descargo')),
  ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0001', 'datos_salud', privado.version_vigente('datos_salud'));
insert into public.fichas_salud (miembro_id, gym_id) values
  ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0');

-- Contacto del atleta 2.
insert into public.contactos_emergencia (gym_id, miembro_id, nombre, telefono) values
  ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0002', 'Mamá de Beto', '8888-0002');

-- ---------------------------------------------------------------------------
-- Atleta 1
-- ---------------------------------------------------------------------------

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);

select is(
  public.completar_perfil('00000000-0000-0000-0000-0000000000a0'),
  array['contacto_emergencia'],
  'sin contacto de emergencia, el perfil no se completa y dice qué falta'
);
select is(
  (select perfil_completo_en from public.miembros where id = '00000000-0000-0000-0000-0000000a0001'),
  null,
  'el perfil queda sin marcar como completo'
);
select throws_ok(
  $$insert into public.contactos_emergencia (gym_id, miembro_id, nombre, telefono)
    values ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0001', 'Papá', 'llámame')$$,
  '23514', null, 'un teléfono que no es número se rechaza'
);
select lives_ok(
  $$insert into public.contactos_emergencia (gym_id, miembro_id, nombre, parentesco, telefono)
    values ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0001', 'Papá de Ana', 'Padre', '+506 8888-0001')$$,
  'la atleta agrega su contacto'
);
select is(
  public.completar_perfil('00000000-0000-0000-0000-0000000000a0'),
  array[]::text[],
  'con un contacto, no falta nada'
);
select isnt(
  (select perfil_completo_en from public.miembros where id = '00000000-0000-0000-0000-0000000a0001'),
  null,
  'y el perfil queda marcado como completo'
);
select throws_ok(
  $$update public.miembros set perfil_completo_en = now() where id = '00000000-0000-0000-0000-0000000a0002'$$,
  '42501', null, 'nadie marca el perfil como completo sin la función'
);
select results_eq(
  'select nombre from public.contactos_emergencia',
  $$values ('Papá de Ana')$$,
  'la atleta solo ve sus contactos'
);
select throws_ok(
  $$insert into public.contactos_emergencia (gym_id, miembro_id, nombre, telefono)
    values ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0002', 'Falso', '8888-9999')$$,
  '42501', null, 'no agrega contactos a nombre de otro'
);
select is_empty(
  $$update public.contactos_emergencia set telefono = '8888-9999' where nombre = 'Mamá de Beto' returning id$$,
  'no edita contactos ajenos'
);
select is_empty(
  $$delete from public.contactos_emergencia where nombre = 'Mamá de Beto' returning id$$,
  'no borra contactos ajenos'
);
select lives_ok(
  $$insert into public.contactos_emergencia (gym_id, miembro_id, nombre, telefono) values
    ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0001', 'Hermana', '8888-0003'),
    ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0001', 'Tío', '8888-0004')$$,
  'agrega hasta 3 contactos'
);
select throws_ok(
  $$insert into public.contactos_emergencia (gym_id, miembro_id, nombre, telefono)
    values ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0001', 'Cuarto', '8888-0005')$$,
  '23514', null, 'un cuarto contacto se rechaza'
);
select lives_ok(
  $$delete from public.contactos_emergencia where miembro_id = '00000000-0000-0000-0000-0000000a0001'$$,
  'la atleta borra sus contactos'
);
select is(
  (select perfil_completo_en from public.miembros where id = '00000000-0000-0000-0000-0000000a0001'),
  null,
  'sin contactos, el perfil vuelve a quedar incompleto'
);

reset role;

-- ---------------------------------------------------------------------------
-- Coach y admins
-- ---------------------------------------------------------------------------

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a003","role":"authenticated"}', true);
select is_empty('select 1 from public.contactos_emergencia', 'sin clases todavía, el coach no ve contactos');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a004","role":"authenticated"}', true);
select results_eq(
  'select nombre from public.contactos_emergencia',
  $$values ('Mamá de Beto')$$,
  'el admin lee los contactos de su gym'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000b004","role":"authenticated"}', true);
select is_empty('select 1 from public.contactos_emergencia', 'el admin de otro gym no ve nada');
select throws_ok(
  $$select public.completar_perfil('00000000-0000-0000-0000-0000000000a0')$$,
  '42501', null, 'no completa el perfil en un gym del que no es miembro'
);

reset role;

-- Borrar a un miembro con contactos no choca con el trigger del último contacto.
select lives_ok(
  $$delete from public.miembros where id = '00000000-0000-0000-0000-0000000a0002'$$,
  'borrar un miembro borra sus contactos sin error'
);

select * from finish();
rollback;
