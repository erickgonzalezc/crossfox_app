-- F6-08: el admin publica anuncios que ven todos los miembros de su gym.
begin;
create extension if not exists pgtap with schema extensions;

select plan(16);

insert into auth.users (id, email)
select ('00000000-0000-0000-0000-00000000' || n)::uuid, n || '@a.test'
from unnest(array['a001', 'a002', 'a098', 'a099', 'b001']) as n;

insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b');

-- Ana es atleta activa; Leo tiene la cuenta pendiente; Beto es de otro gym.
insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre) values
  ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a001', '{atleta}', 'activo', 'Ana'),
  ('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a002', '{atleta}', 'pendiente', 'Leo'),
  ('00000000-0000-0000-0000-0000000a0098', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a098', '{coach}', 'activo', 'Coach'),
  ('00000000-0000-0000-0000-0000000a0099', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a099', '{admin}', 'activo', 'Admin'),
  ('00000000-0000-0000-0000-0000000b0001', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b001', '{atleta}', 'activo', 'Beto');

-- Uno que ya venció ayer, cargado directo.
insert into public.anuncios (id, gym_id, titulo, hasta) values
  ('00000000-0000-0000-0000-00000000f001', '00000000-0000-0000-0000-0000000000a0', 'Cerrado por lluvia',
   privado.hoy('00000000-0000-0000-0000-0000000000a0') - 1);

create temporary table publicado (id uuid);
grant select, insert on publicado to authenticated;

set local role anon;
select throws_ok($$ select * from public.anuncios $$, '42501', null, 'sin sesión no se leen');

-- Ni el atleta ni el coach publican.
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select throws_ok(
  $$ select public.publicar_anuncio('00000000-0000-0000-0000-0000000000a0', 'Hola', '', null) $$,
  'P0001', 'Solo el admin del gym publica anuncios', 'el atleta no publica'
);
select throws_ok(
  $$ insert into public.anuncios (gym_id, titulo) values ('00000000-0000-0000-0000-0000000000a0', 'Directo') $$,
  '42501', null, 'ni escribe la tabla directo'
);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a098","role":"authenticated"}', true);
select throws_ok(
  $$ select public.publicar_anuncio('00000000-0000-0000-0000-0000000000a0', 'Hola', '', null) $$,
  'P0001', 'Solo el admin del gym publica anuncios', 'el coach tampoco'
);

-- El admin publica.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a099","role":"authenticated"}', true);
select lives_ok(
  $$ insert into publicado select public.publicar_anuncio('00000000-0000-0000-0000-0000000000a0',
       '  Feriado el 1 de enero  ', 'No hay clases ese día.', privado.hoy('00000000-0000-0000-0000-0000000000a0') + 2) $$,
  'el admin publica un anuncio'
);
select is((select titulo from public.anuncios where id = (select id from publicado)), 'Feriado el 1 de enero',
  'el título se guarda sin espacios de más');
select is((select creado_por from public.anuncios where id = (select id from publicado)),
  '00000000-0000-0000-0000-0000000a0099'::uuid, 'queda quién lo publicó');
select throws_ok(
  $$ select public.publicar_anuncio('00000000-0000-0000-0000-0000000000a0', 'Tarde', '',
       privado.hoy('00000000-0000-0000-0000-0000000000a0') - 1) $$,
  'P0001', 'El último día no puede ser antes de hoy', 'el último día no puede ser pasado'
);
select throws_ok(
  $$ select public.publicar_anuncio('00000000-0000-0000-0000-0000000000a0', ' x ', '', null) $$,
  '23514', null, 'el título tiene al menos 2 letras'
);
select is((select count(*) from public.anuncios)::int, 2, 'el admin ve también el vencido');

-- Quién lo ve.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select is((select string_agg(titulo, ',') from public.anuncios), 'Feriado el 1 de enero',
  'el atleta ve el vigente y no el vencido');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a002","role":"authenticated"}', true);
select is((select count(*) from public.anuncios)::int, 1, 'con la cuenta pendiente también lo ve');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000b001","role":"authenticated"}', true);
select is((select count(*) from public.anuncios)::int, 0, 'otro gym no lo ve');

-- Quitarlo.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select throws_ok(
  $$ select public.quitar_anuncio((select id from publicado)) $$,
  'P0001', 'Solo el admin del gym quita anuncios', 'el atleta no lo quita'
);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a099","role":"authenticated"}', true);
select lives_ok($$ select public.quitar_anuncio((select id from publicado)) $$, 'el admin lo quita');
reset role;

select is(
  (select string_agg(accion, ',' order by id) from public.auditoria where tabla = 'anuncios'),
  'publicar_anuncio,quitar_anuncio',
  'publicar y quitar quedan en la auditoría'
);

select * from finish();
rollback;
