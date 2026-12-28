-- F1-05: fotos de perfil. Cada quien sube y cambia solo su foto, los miembros
-- ven las de su gym, nadie ve las de otro gym, y foto_path no puede apuntar a
-- la foto de otra persona.
begin;
create extension if not exists pgtap with schema extensions;

select plan(14);

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-00000000a001', 'atleta1@a.test'),
  ('00000000-0000-0000-0000-00000000a002', 'atleta2@a.test'),
  ('00000000-0000-0000-0000-00000000b001', 'atleta@b.test');

insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b');

insert into public.miembros (id, gym_id, usuario_id, estado, nombre) values
  ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a001', 'activo', 'Atleta Uno'),
  ('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a002', 'pendiente', 'Atleta Dos'),
  ('00000000-0000-0000-0000-0000000b0001', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b001', 'activo', 'Atleta B');

-- Fotos que ya existen: la del atleta 2 (gym A) y la del atleta de B.
insert into storage.objects (bucket_id, name) values
  ('fotos-perfil', '00000000-0000-0000-0000-0000000000a0/00000000-0000-0000-0000-0000000a0002/foto.jpg'),
  ('fotos-perfil', '00000000-0000-0000-0000-0000000000b0/00000000-0000-0000-0000-0000000b0001/foto.jpg');

select results_eq(
  $$select public, file_size_limit from storage.buckets where id = 'fotos-perfil'$$,
  $$values (false, 1048576::bigint)$$,
  'el bucket fotos-perfil es privado y acepta hasta 1 MB'
);

-- ---------------------------------------------------------------------------
-- Atleta 1 (gym A)
-- ---------------------------------------------------------------------------

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);

select lives_ok(
  $$insert into storage.objects (bucket_id, name)
    values ('fotos-perfil', '00000000-0000-0000-0000-0000000000a0/00000000-0000-0000-0000-0000000a0001/foto.jpg')$$,
  'el atleta sube su foto a su carpeta'
);
select throws_ok(
  $$insert into storage.objects (bucket_id, name)
    values ('fotos-perfil', '00000000-0000-0000-0000-0000000000a0/00000000-0000-0000-0000-0000000a0002/otra.jpg')$$,
  '42501', null, 'el atleta no sube a la carpeta de otro atleta'
);
select throws_ok(
  $$insert into storage.objects (bucket_id, name)
    values ('fotos-perfil', '00000000-0000-0000-0000-0000000000b0/00000000-0000-0000-0000-0000000a0001/foto.jpg')$$,
  '42501', null, 'el atleta no sube a un gym del que no es miembro'
);
select throws_ok(
  $$insert into storage.objects (bucket_id, name) values ('fotos-perfil', 'cualquier/cosa/foto.jpg')$$,
  '42501', null, 'una ruta con otro formato se rechaza sin romper la política'
);
select is(
  (select count(*)::int from storage.objects where bucket_id = 'fotos-perfil'),
  2,
  'el atleta ve las 2 fotos de su gym'
);
select is_empty(
  $$select 1 from storage.objects where name like '00000000-0000-0000-0000-0000000000b0/%'$$,
  'el atleta no ve las fotos de otro gym'
);
select is_empty(
  $$update storage.objects set metadata = '{}'
    where name like '%/00000000-0000-0000-0000-0000000a0002/%' returning id$$,
  'el atleta no cambia la foto de otro atleta'
);
select isnt_empty(
  $$update public.miembros
    set foto_path = '00000000-0000-0000-0000-0000000000a0/00000000-0000-0000-0000-0000000a0001/foto.jpg'
    where id = '00000000-0000-0000-0000-0000000a0001' returning id$$,
  'el atleta guarda la ruta de su foto en su perfil'
);
select throws_ok(
  $$update public.miembros
    set foto_path = '00000000-0000-0000-0000-0000000000a0/00000000-0000-0000-0000-0000000a0002/foto.jpg'
    where id = '00000000-0000-0000-0000-0000000a0001'$$,
  '23514', null, 'el atleta no puede poner como suya la foto de otro'
);

reset role;

-- ---------------------------------------------------------------------------
-- Atleta 2 (gym A, pendiente): también puede subir y ver
-- ---------------------------------------------------------------------------

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a002","role":"authenticated"}', true);

select isnt_empty(
  $$update storage.objects set metadata = '{}'
    where name like '%/00000000-0000-0000-0000-0000000a0002/%' returning id$$,
  'un atleta pendiente cambia su propia foto'
);

reset role;

-- ---------------------------------------------------------------------------
-- Atleta del gym B
-- ---------------------------------------------------------------------------

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000b001","role":"authenticated"}', true);

select results_eq(
  $$select name from storage.objects where bucket_id = 'fotos-perfil'$$,
  $$values ('00000000-0000-0000-0000-0000000000b0/00000000-0000-0000-0000-0000000b0001/foto.jpg')$$,
  'el atleta de B ve solo la foto de su gym'
);

reset role;

-- ---------------------------------------------------------------------------
-- Sin sesión
-- ---------------------------------------------------------------------------

set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);

select is_empty(
  $$select 1 from storage.objects where bucket_id = 'fotos-perfil'$$,
  'sin sesión no se ve ninguna foto'
);
select throws_ok(
  $$insert into storage.objects (bucket_id, name)
    values ('fotos-perfil', '00000000-0000-0000-0000-0000000000a0/00000000-0000-0000-0000-0000000a0001/x.jpg')$$,
  '42501', null, 'sin sesión no se sube nada'
);

reset role;

select * from finish();
rollback;
