-- F1-18: el admin genera una contraseña temporal y la marca obliga a cambiarla.
begin;
create extension if not exists pgtap with schema extensions;

select plan(17);

insert into auth.users (id, email, encrypted_password, raw_app_meta_data) values
  ('00000000-0000-0000-0000-00000000a001', 'ana@a.test', extensions.crypt('vieja-clave', extensions.gen_salt('bf')),
   '{"provider":"email","providers":["email"]}'),
  ('00000000-0000-0000-0000-00000000a002', 'doble@a.test', '', '{}'),
  ('00000000-0000-0000-0000-00000000a098', 'coach@a.test', '', '{"provider":"email"}'),
  ('00000000-0000-0000-0000-00000000a099', 'admin@a.test', '', '{}'),
  ('00000000-0000-0000-0000-00000000b099', 'admin@b.test', '', '{}');

insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre) values
  ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a001', '{atleta}', 'activo', 'Ana'),
  ('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a002', '{atleta}', 'activo', 'Doble'),
  ('00000000-0000-0000-0000-0000000a0098', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a098', '{coach}', 'activo', 'Coach'),
  ('00000000-0000-0000-0000-0000000a0099', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a099', '{admin}', 'activo', 'Admin'),
  ('00000000-0000-0000-0000-0000000b0002', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000a002', '{atleta}', 'pendiente', 'Doble'),
  ('00000000-0000-0000-0000-0000000b0099', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b099', '{admin}', 'activo', 'Admin B');

-- Ana tiene la sesión abierta en dos celulares.
insert into auth.sessions (id, user_id) values
  ('00000000-0000-0000-0000-00000000e001', '00000000-0000-0000-0000-00000000a001'),
  ('00000000-0000-0000-0000-00000000e002', '00000000-0000-0000-0000-00000000a001');

create temporary table claves (nombre text primary key, clave text);
grant select, insert on claves to authenticated;

-- ---------------------------------------------------------------------------
-- Quién puede generarla
-- ---------------------------------------------------------------------------

set local role anon;
select throws_ok(
  $$ select public.generar_clave_temporal('00000000-0000-0000-0000-0000000a0001') $$,
  '42501', null, 'sin sesión no se puede'
);

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select throws_ok(
  $$ select public.generar_clave_temporal('00000000-0000-0000-0000-0000000a0098') $$,
  'P0001', 'Solo el admin del gym genera contraseñas temporales', 'el atleta no'
);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a098","role":"authenticated"}', true);
select throws_ok(
  $$ select public.generar_clave_temporal('00000000-0000-0000-0000-0000000a0001') $$,
  'P0001', 'Solo el admin del gym genera contraseñas temporales', 'el coach tampoco'
);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000b099","role":"authenticated"}', true);
select throws_ok(
  $$ select public.generar_clave_temporal('00000000-0000-0000-0000-0000000a0001') $$,
  'P0001', 'Solo el admin del gym genera contraseñas temporales', 'ni el admin de otro gym'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a099","role":"authenticated"}', true);
select throws_ok(
  $$ select public.generar_clave_temporal('00000000-0000-0000-0000-0000000a0099') $$,
  'P0001', 'No se genera una contraseña temporal para un admin', 'el admin no se la genera a sí mismo'
);
select throws_ok(
  $$ select public.generar_clave_temporal('00000000-0000-0000-0000-0000000a0002') $$,
  'P0001', 'Esta cuenta también es de otro gym', 'ni a quien también es de otro gym'
);

-- ---------------------------------------------------------------------------
-- El admin la genera para Ana
-- ---------------------------------------------------------------------------

insert into claves values ('ana', public.generar_clave_temporal('00000000-0000-0000-0000-0000000a0001'));
select matches((select clave from claves where nombre = 'ana'), '^[a-hjkmnp-z2-9]{10}$',
  'son 10 caracteres sin letras ni números confusos');
select isnt(
  public.generar_clave_temporal('00000000-0000-0000-0000-0000000a0098'),
  (select clave from claves where nombre = 'ana'),
  'cada contraseña es distinta (la del coach no es la de Ana)'
);
select is(
  (select clave_temporal_en is not null from public.miembros_con_correo('00000000-0000-0000-0000-0000000000a0')
   where id = '00000000-0000-0000-0000-0000000a0001'),
  true, 'el admin ve en Equipo que Ana tiene una contraseña temporal'
);
select is(
  (select count(*) from public.miembros_con_correo('00000000-0000-0000-0000-0000000000a0') where clave_temporal_en is null)::int,
  2, 'los demás no'
);

reset role;

select is(
  (select encrypted_password = extensions.crypt(c.clave, encrypted_password)
   from auth.users, claves c where id = '00000000-0000-0000-0000-00000000a001' and c.nombre = 'ana'),
  true, 'Ana entra con la contraseña temporal'
);
select is(
  (select encrypted_password = extensions.crypt('vieja-clave', encrypted_password)
   from auth.users where id = '00000000-0000-0000-0000-00000000a001'),
  false, 'y ya no con la anterior'
);
select is(
  (select raw_app_meta_data ->> 'provider' || '|' || (raw_app_meta_data ? 'clave_temporal_en')::text
   from auth.users where id = '00000000-0000-0000-0000-00000000a001'),
  'email|true', 'la cuenta queda marcada sin perder lo demás de app_metadata'
);
select is(
  (select count(*) from auth.sessions where user_id = '00000000-0000-0000-0000-00000000a001')::int,
  0, 'se cierran sus sesiones abiertas'
);
select is(
  (select count(*) from public.auditoria
   where accion = 'generar_clave_temporal' and registro_id = '00000000-0000-0000-0000-0000000a0001'
     and despues = '{"sesiones_cerradas": 2}'::jsonb)::int,
  1, 'queda en la auditoría, sin la contraseña'
);

-- ---------------------------------------------------------------------------
-- Ana pone su propia contraseña (Supabase Auth cambia solo encrypted_password)
-- ---------------------------------------------------------------------------

update auth.users set encrypted_password = extensions.crypt('mi-clave-nueva', extensions.gen_salt('bf'))
where id = '00000000-0000-0000-0000-00000000a001';
select is(
  (select raw_app_meta_data from auth.users where id = '00000000-0000-0000-0000-00000000a001'),
  '{"provider":"email","providers":["email"]}'::jsonb,
  'al poner la suya, la marca se quita y lo demás queda igual'
);

-- Un cambio de contraseña sin marca no toca app_metadata.
update auth.users set encrypted_password = extensions.crypt('otra', extensions.gen_salt('bf'))
where id = '00000000-0000-0000-0000-00000000a099';
select is(
  (select raw_app_meta_data from auth.users where id = '00000000-0000-0000-0000-00000000a099'),
  '{}'::jsonb, 'sin marca, el trigger no cambia nada'
);

select * from finish();
rollback;
