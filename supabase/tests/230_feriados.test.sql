-- F3-11: un feriado cancela en un paso las sesiones del día, la generación se
-- lo salta, y quitarlo las devuelve.
begin;
create extension if not exists pgtap with schema extensions;

select plan(15);

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-00000000a001', 'atleta@a.test'),
  ('00000000-0000-0000-0000-00000000a009', 'admin@a.test'),
  ('00000000-0000-0000-0000-00000000b009', 'admin@b.test');

insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre) values
  ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a001', '{atleta}', 'activo', 'Atleta'),
  ('00000000-0000-0000-0000-0000000a0009', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a009', '{admin}', 'activo', 'Admin'),
  ('00000000-0000-0000-0000-0000000b0009', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b009', '{admin}', 'activo', 'Admin B');

insert into public.tipos_clase (id, gym_id, nombre) values
  ('00000000-0000-0000-0000-00000000a0c1', '00000000-0000-0000-0000-0000000000a0', 'CrossFit');

create temporary table dia as
  select privado.hoy('00000000-0000-0000-0000-0000000000a0') as hoy,
         extract(isodow from privado.hoy('00000000-0000-0000-0000-0000000000a0') + 1)::smallint as manana;
grant select on dia to authenticated;

-- Mañana: dos clases del horario (y otra vez en 8 días).
insert into public.plantillas_clase (id, gym_id, tipo_clase_id, dia_semana, hora_inicio, cupo)
select x.id::uuid, '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0c1', manana, x.hora::time, 15
from dia, (values ('00000000-0000-0000-0000-00000000a0a1', '06:00'), ('00000000-0000-0000-0000-00000000a0a2', '18:00')) as x(id, hora);

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a009","role":"authenticated"}', true);

-- Y una clase especial mañana.
create temporary table especial as
  select public.crear_sesion('00000000-0000-0000-0000-0000000000a0', (select hoy + 1 from dia), '10:00', 60,
    '00000000-0000-0000-0000-00000000a0c1', 20) as id;

-- ---------------------------------------------------------------------------
-- Registrar
-- ---------------------------------------------------------------------------

create temporary table registro as
  select public.registrar_feriado('00000000-0000-0000-0000-0000000000a0', (select hoy + 1 from dia), '  Año Nuevo ') as canceladas;

select is((select canceladas from registro), 3, 'el feriado cancela las tres clases del día en un paso');
select is(
  (select string_agg(distinct estado || ': ' || motivo_cancelacion, ', ') from public.sesiones
   where fecha_local = (select hoy + 1 from dia)),
  'cancelada: Año Nuevo',
  'también la especial, con el nombre del feriado como motivo'
);
select is(
  (select count(*) from public.sesiones where fecha_local = (select hoy + 8 from dia) and estado = 'programada'),
  2::bigint,
  'las otras fechas no se tocan'
);
select throws_ok(
  $$ select public.registrar_feriado('00000000-0000-0000-0000-0000000000a0', (select hoy + 1 from dia), 'Otro') $$,
  '23505', null,
  'un día tiene un solo feriado'
);
select throws_ok(
  $$ select public.registrar_feriado('00000000-0000-0000-0000-0000000000a0', (select hoy - 1 from dia), 'Ayer') $$,
  '22023', null,
  'un feriado no se registra en el pasado'
);

-- Un feriado lejano: la generación no crea clases ese día.
select is(
  public.registrar_feriado('00000000-0000-0000-0000-0000000000a0', (select hoy + 8 + 7 from dia), 'Lejano'),
  0,
  'un feriado más allá de las clases creadas no cancela nada todavía'
);
reset role;
select is(privado.generar_sesiones('00000000-0000-0000-0000-0000000000a0'), 0, 'la generación no crea nada nuevo');
-- Simula que ya llegó la fecha: generar con el feriado en la ventana.
delete from public.feriados where nombre = 'Lejano';
insert into public.feriados (gym_id, fecha, nombre)
select '00000000-0000-0000-0000-0000000000a0', hoy + 8, 'En ventana' from dia;
delete from public.sesiones where fecha_local = (select hoy + 8 from dia);
select is(privado.generar_sesiones('00000000-0000-0000-0000-0000000000a0'), 0, 'la generación se salta los feriados');
delete from public.feriados where nombre = 'En ventana';
select is(privado.generar_sesiones('00000000-0000-0000-0000-0000000000a0'), 2, 'sin feriado, vuelven a crearse');

-- ---------------------------------------------------------------------------
-- Cambiar el horario no revive el feriado
-- ---------------------------------------------------------------------------

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a009","role":"authenticated"}', true);
update public.plantillas_clase set cupo = 25 where id = '00000000-0000-0000-0000-00000000a0a1';
select is(
  (select count(*) from public.sesiones where fecha_local = (select hoy + 1 from dia) and estado = 'programada'),
  0::bigint,
  'cambiar la plantilla no crea clases en el feriado'
);

-- ---------------------------------------------------------------------------
-- Quitar
-- ---------------------------------------------------------------------------

select is(
  public.quitar_feriado((select id from public.feriados where fecha = (select hoy + 1 from dia))),
  3,
  'quitar el feriado devuelve las clases que canceló'
);
select is(
  (select count(*) from public.sesiones where fecha_local = (select hoy + 1 from dia) and estado = 'programada'),
  3::bigint,
  'y quedan programadas otra vez'
);
select is(
  (select string_agg(accion, ', ' order by id) from public.auditoria where tabla = 'feriados'),
  'registrar_feriado, registrar_feriado, quitar_feriado',
  'registrar y quitar quedan en la auditoría'
);

-- ---------------------------------------------------------------------------
-- Quién puede
-- ---------------------------------------------------------------------------

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select throws_ok(
  $$ select public.registrar_feriado('00000000-0000-0000-0000-0000000000a0', (select hoy + 2 from dia), 'Mío') $$,
  '42501', null,
  'el atleta no registra feriados'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000b009","role":"authenticated"}', true);
select throws_ok(
  $$ select public.registrar_feriado('00000000-0000-0000-0000-0000000000a0', (select hoy + 2 from dia), 'Ajeno') $$,
  '42501', null,
  'ni el admin de otro gym'
);

select * from finish();
rollback;
