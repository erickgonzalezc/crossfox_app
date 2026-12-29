-- Vigencia en meses (pedido del dueño del gym, 2026-12-29). Cada membresía
-- tiene un día de corte y la renovación lo hereda, para que no se corra en
-- febrero.
begin;
create extension if not exists pgtap with schema extensions;

select plan(17);

-- ---------------------------------------------------------------------------
-- El cálculo del fin
-- ---------------------------------------------------------------------------

select is(privado.fin_membresia('2026-12-29', 1, 'meses', 28), date '2027-01-28',
  'empieza el 29 de diciembre: vence el 28 de enero');
select is(privado.fin_membresia('2027-01-01', 1, 'meses', 31), date '2027-01-31',
  'empieza el 1: vence el último día del mes');
select is(privado.fin_membresia('2027-02-01', 1, 'meses', 31), date '2027-02-28',
  'el último día de febrero');
select is(privado.fin_membresia('2027-01-30', 1, 'meses', 29), date '2027-02-28',
  'un corte que febrero no tiene vence el último día de febrero');
select is(privado.fin_membresia('2027-03-01', 1, 'meses', 29), date '2027-03-29',
  'y en marzo vuelve a su día');
select is(privado.fin_membresia('2027-01-15', 3, 'meses', 14), date '2027-04-14',
  'tres meses desde el 15 de enero: vence el 14 de abril');
select is(privado.fin_membresia('2027-01-15', 1, 'dias', null), date '2027-01-15',
  'la clase suelta (1 día) vence el mismo día');

-- ---------------------------------------------------------------------------
-- Renovaciones encadenadas
-- ---------------------------------------------------------------------------

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-00000000a001', 'ana@a.test'),
  ('00000000-0000-0000-0000-00000000a002', 'beto@a.test'),
  ('00000000-0000-0000-0000-00000000a003', 'coach@a.test'),
  ('00000000-0000-0000-0000-00000000a004', 'admin@a.test');

insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre) values
  ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a001', '{atleta}', 'activo', 'Ana'),
  ('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a002', '{atleta}', 'activo', 'Beto'),
  ('00000000-0000-0000-0000-0000000a0003', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a003', '{coach}', 'activo', 'Coach'),
  ('00000000-0000-0000-0000-0000000a0004', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a004', '{admin}', 'activo', 'Admin');

insert into public.planes (id, gym_id, nombre, precio, tipo_limite, vigencia) values
  ('00000000-0000-0000-0000-00000000a0d1', '00000000-0000-0000-0000-0000000000a0', 'Mensual', 35000, 'ilimitado', 1);

select throws_ok(
  $$ insert into public.planes (gym_id, nombre, precio, tipo_limite, vigencia)
     values ('00000000-0000-0000-0000-0000000000a0', 'Eterno', 1, 'ilimitado', 25) $$,
  '23514', null,
  'la vigencia en meses va de 1 a 24'
);
select is(
  (select vigencia_unidad from public.planes where id = '00000000-0000-0000-0000-00000000a0d1'),
  'meses',
  'un plan nuevo se mide en meses si no se dice otra cosa'
);

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a004","role":"authenticated"}', true);

-- Ana: el ejemplo del dueño, vence el 28 de cada mes. Tres meses seguidos,
-- las dos renovaciones con la fecha que propone la base.
do $$
begin
  perform public.asignar_plan('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-00000000a0d1', '2026-12-29');
  perform public.asignar_plan('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-00000000a0d1');
  perform public.asignar_plan('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-00000000a0d1');
end $$;

select is(
  (select string_agg(inicio || ' a ' || fin, ', ' order by inicio)
   from public.membresias where miembro_id = '00000000-0000-0000-0000-0000000a0001'),
  '2026-12-29 a 2027-01-28, 2027-01-29 a 2027-02-28, 2027-03-01 a 2027-03-28',
  'vence el 28 de cada mes, también después de febrero'
);
select is(
  (select array_agg(distinct dia_corte) from public.membresias where miembro_id = '00000000-0000-0000-0000-0000000a0001'),
  array[28]::smallint[],
  'las renovaciones heredan el día de corte'
);

-- Beto: empieza el 1 de enero, vence el último día de cada mes.
do $$
begin
  perform public.asignar_plan('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-00000000a0d1', '2027-01-01');
  perform public.asignar_plan('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-00000000a0d1');
  perform public.asignar_plan('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-00000000a0d1');
end $$;

select is(
  (select string_agg(fin::text, ', ' order by inicio)
   from public.membresias where miembro_id = '00000000-0000-0000-0000-0000000a0002'),
  '2027-01-31, 2027-02-28, 2027-03-31',
  'empezar el 1 vence el último día de cada mes'
);

select is(
  public.fin_sugerido('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-00000000a0d1', '2027-03-29'),
  date '2027-04-28',
  'la pantalla muestra el fin con el mismo cálculo'
);
select is(
  public.fin_sugerido('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-00000000a0d1', '2027-05-10'),
  date '2027-06-09',
  'después de un hueco, el corte sale de la nueva fecha de inicio'
);

reset role;
select throws_ok(
  $$ update public.membresias set dia_corte = 5 where miembro_id = '00000000-0000-0000-0000-0000000a0001' $$,
  '22023', null,
  'el día de corte no se cambia después'
);
select is(
  (select fin from public.membresias where miembro_id = '00000000-0000-0000-0000-0000000a0002' and inicio = '2027-01-01'),
  date '2027-01-31',
  'nada cambió'
);

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a003","role":"authenticated"}', true);
select throws_ok(
  $$ select public.fin_sugerido('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-00000000a0d1', '2027-03-29') $$,
  '42501', null,
  'solo el admin consulta el fin sugerido'
);

select * from finish();
rollback;
