-- F4-05: la unidad de los pesos del WOD (kg o lb) y la del box.
begin;
create extension if not exists pgtap with schema extensions;

select plan(5);

insert into auth.users (id, email) values ('00000000-0000-0000-0000-00000000a098', 'coach@a.test');
insert into public.gyms (id, nombre, slug) values ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a');
insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre) values
  ('00000000-0000-0000-0000-0000000a0098', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a098', '{coach}', 'activo', 'Coach');

select lives_ok(
  $$ update public.gyms set configuracion = configuracion || '{"unidad_peso": "lb"}' where id = '00000000-0000-0000-0000-0000000000a0' $$,
  'el box trabaja en libras'
);
select throws_ok(
  $$ update public.gyms set configuracion = configuracion || '{"unidad_peso": "oz"}' where id = '00000000-0000-0000-0000-0000000000a0' $$,
  '23514', null, 'solo kg o lb'
);

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a098","role":"authenticated"}', true);

insert into public.wods (id, gym_id, fecha, titulo, descripcion) values
  ('00000000-0000-0000-0000-00000000a0f1', '00000000-0000-0000-0000-0000000000a0', current_date + 30, 'Sin unidad', 'X');
select is((select unidad_peso from public.wods where id = '00000000-0000-0000-0000-00000000a0f1'), 'kg',
  'un WOD sin unidad queda en kilos');
select lives_ok(
  $$ update public.wods set unidad_peso = 'lb' where id = '00000000-0000-0000-0000-00000000a0f1' $$,
  'el coach lo cambia a libras'
);
select throws_ok(
  $$ update public.wods set unidad_peso = 'oz' where id = '00000000-0000-0000-0000-00000000a0f1' $$,
  '23514', null, 'y nada más que kg o lb'
);

select * from finish();
rollback;
