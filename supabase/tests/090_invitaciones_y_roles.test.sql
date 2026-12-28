-- F1-04: invitaciones y roles. Criterio del plan: un coach puede iniciar
-- sesión con permisos de coach. Aquí: la invitación lo hace coach activo, y
-- con eso tiene los permisos de coach (ve a los miembros del gym).
begin;
create extension if not exists pgtap with schema extensions;

select plan(25);

insert into auth.users (id, email, email_confirmed_at) values
  ('00000000-0000-0000-0000-00000000a004', 'admin@a.test', now()),
  ('00000000-0000-0000-0000-00000000a001', 'atleta@a.test', now()),
  ('00000000-0000-0000-0000-00000000c001', 'coach.nueva@a.test', now()),
  ('00000000-0000-0000-0000-00000000c002', 'otra@a.test', now()),
  ('00000000-0000-0000-0000-00000000b004', 'admin@b.test', now());

insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre) values
  ('00000000-0000-0000-0000-0000000a0004', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a004', '{admin}', 'activo', 'Admin'),
  ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a001', '{atleta}', 'pendiente', 'Atleta'),
  ('00000000-0000-0000-0000-0000000b0004', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b004', '{admin}', 'activo', 'Admin B');

create temporary table tokens (nombre text primary key, token text);
grant select, insert on tokens to authenticated;

-- ---------------------------------------------------------------------------
-- Admin del gym A crea invitaciones
-- ---------------------------------------------------------------------------

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a004","role":"authenticated"}', true);

insert into tokens values
  ('coach', public.crear_invitacion('00000000-0000-0000-0000-0000000000a0', ' Coach.Nueva@a.test ', array['coach', 'atleta'])),
  ('anulada', public.crear_invitacion('00000000-0000-0000-0000-0000000000a0', 'otra@a.test', array['coach']));

select matches((select token from tokens where nombre = 'coach'), '^[0-9a-f]{48}$', 'el admin recibe un token largo y aleatorio');
select results_eq(
  $$select correo, roles from public.invitaciones where correo = 'coach.nueva@a.test'$$,
  $$values ('coach.nueva@a.test', array['coach', 'atleta'])$$,
  'la invitación guarda el correo normalizado y los roles'
);
select throws_ok(
  'select token_hash from public.invitaciones',
  '42501', null, 'ni el admin lee el hash del token'
);
select is(
  (select count(*)::int from public.invitaciones i where i.id is not null),
  2,
  'el admin ve las invitaciones de su gym'
);
select lives_ok(
  $$select public.anular_invitacion((select id from public.invitaciones where correo = 'otra@a.test'))$$,
  'el admin anula una invitación'
);
select throws_ok(
  $$select public.crear_invitacion('00000000-0000-0000-0000-0000000000a0', 'x@a.test', array['dueno'])$$,
  '23514', null, 'un rol que no existe se rechaza'
);
select throws_ok(
  $$select public.crear_invitacion('00000000-0000-0000-0000-0000000000b0', 'x@b.test', array['coach'])$$,
  '42501', null, 'no invita en otro gym'
);

reset role;
grant select on tokens to anon;

-- ---------------------------------------------------------------------------
-- Sin sesión: la pantalla de la invitación
-- ---------------------------------------------------------------------------

set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);

select results_eq(
  $$select correo, roles from public.invitacion_publica('gym-a', (select token from tokens where nombre = 'coach'))$$,
  $$values ('coach.nueva@a.test', array['coach', 'atleta'])$$,
  'con el token vigente se ve para quién es la invitación'
);
select is_empty(
  $$select * from public.invitacion_publica('gym-a', (select token from tokens where nombre = 'anulada'))$$,
  'una invitación anulada no se muestra'
);
select is_empty(
  $$select * from public.invitacion_publica('gym-b', (select token from tokens where nombre = 'coach'))$$,
  'el token no sirve en otro gym'
);
select throws_ok('select 1 from public.invitaciones', '42501', null, 'sin sesión no se leen las invitaciones');

reset role;

-- ---------------------------------------------------------------------------
-- La coach invitada y otra cuenta
-- ---------------------------------------------------------------------------

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000c002","role":"authenticated"}', true);

select throws_ok(
  $$select public.aceptar_invitacion('gym-a', (select token from tokens where nombre = 'coach'))$$,
  '42501', null, 'otra cuenta no acepta una invitación ajena aunque tenga el enlace'
);
select throws_ok(
  $$select public.aceptar_invitacion('gym-a', (select token from tokens where nombre = 'anulada'))$$,
  '22023', null, 'una invitación anulada no se acepta'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000c001","role":"authenticated"}', true);

select lives_ok(
  $$select public.aceptar_invitacion('gym-a', (select token from tokens where nombre = 'coach'))$$,
  'la coach invitada acepta con su cuenta'
);
select results_eq(
  'select roles, estado from public.miembros where usuario_id = auth.uid()',
  $$values (array['atleta', 'coach'], 'activo')$$,
  'queda como coach (y atleta) activa en el gym'
);
select is(
  (select count(*)::int from public.miembros),
  3,
  'con permisos de coach ve a los miembros de su gym'
);
select throws_ok(
  $$select public.aceptar_invitacion('gym-a', (select token from tokens where nombre = 'coach'))$$,
  '22023', null, 'la invitación sirve una sola vez'
);
select throws_ok(
  $$select public.asignar_roles('00000000-0000-0000-0000-0000000a0001', array['coach'])$$,
  '42501', null, 'un coach no asigna roles'
);
select throws_ok(
  $$select * from public.miembros_con_correo('00000000-0000-0000-0000-0000000000a0')$$,
  '42501', null, 'un coach no ve los correos de los miembros'
);

reset role;

-- ---------------------------------------------------------------------------
-- Admin asigna roles a un miembro existente
-- ---------------------------------------------------------------------------

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a004","role":"authenticated"}', true);

select lives_ok(
  $$select public.asignar_roles('00000000-0000-0000-0000-0000000a0001', array['coach', 'atleta'], 'activo')$$,
  'el admin hace coach a un atleta y lo activa'
);
select results_eq(
  $$select roles, estado from public.miembros where id = '00000000-0000-0000-0000-0000000a0001'$$,
  $$values (array['atleta', 'coach'], 'activo')$$,
  'el atleta quedó como coach activo'
);
select throws_ok(
  $$select public.asignar_roles('00000000-0000-0000-0000-0000000a0004', array['coach'])$$,
  '23514', null, 'el único admin no se quita el rol: el gym se quedaría sin admin'
);
select results_eq(
  $$select correo from public.miembros_con_correo('00000000-0000-0000-0000-0000000000a0') order by correo$$,
  $$values ('admin@a.test'), ('atleta@a.test'), ('coach.nueva@a.test')$$,
  'el admin ve el correo de los miembros de su gym'
);
select throws_ok(
  $$select * from public.miembros_con_correo('00000000-0000-0000-0000-0000000000b0')$$,
  '42501', null, 'el admin no ve los correos de otro gym'
);

reset role;

select results_eq(
  $$select accion from public.auditoria
    where accion in ('crear_invitacion', 'anular_invitacion', 'aceptar_invitacion', 'asignar_roles')
    order by id$$,
  $$values ('crear_invitacion'), ('crear_invitacion'), ('anular_invitacion'), ('aceptar_invitacion'), ('asignar_roles')$$,
  'invitar, anular, aceptar y asignar roles quedan en la auditoría'
);

select * from finish();
rollback;
