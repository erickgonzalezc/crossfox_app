-- F3-10: las reglas de horario se calculan con la hora del servidor en la zona
-- del gym (America/Costa_Rica, UTC-6 todo el año), nunca con la del celular.
--
-- Los casos difíciles son los que caen en otro día en UTC: el viernes a las
-- 23:59 en Costa Rica ya es sábado en UTC, y una clase del sábado a las 23:00
-- ya es domingo en UTC.
begin;
create extension if not exists pgtap with schema extensions;

select plan(15);

insert into auth.users (id, email)
select ('00000000-0000-0000-0000-00000000a0' || n)::uuid, 'u' || n || '@a.test'
from unnest(array['01','02']) as n;

insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b');
update public.gyms set configuracion = configuracion || '{"apertura_semana_hora": 6}'
where id = '00000000-0000-0000-0000-0000000000b0';

-- ---------------------------------------------------------------------------
-- La ventana del sábado. El 8 de enero de 2027 es viernes.
-- ---------------------------------------------------------------------------

select is(privado.ultimo_dia_reservable('00000000-0000-0000-0000-0000000000a0', '2027-01-09 05:59+00'), '2027-01-10'::date,
  'viernes 23:59 en Costa Rica (ya sábado en UTC): solo esta semana');
select is(privado.ultimo_dia_reservable('00000000-0000-0000-0000-0000000000a0', '2027-01-09 06:00+00'), '2027-01-17'::date,
  'sábado 00:00 en Costa Rica: abre la semana siguiente');
select is(privado.ultimo_dia_reservable('00000000-0000-0000-0000-0000000000a0', '2027-01-11 05:59+00'), '2027-01-17'::date,
  'domingo 23:59 en Costa Rica (ya lunes en UTC): sigue abierta la semana siguiente');
select is(privado.ultimo_dia_reservable('00000000-0000-0000-0000-0000000000a0', '2027-01-11 06:00+00'), '2027-01-17'::date,
  'lunes 00:00 en Costa Rica: esa semana pasa a ser la actual');
select is(privado.ultimo_dia_reservable('00000000-0000-0000-0000-0000000000b0', '2027-01-09 11:59+00'), '2027-01-10'::date,
  'con apertura a las 6: sábado 05:59 todavía no abre');
select is(privado.ultimo_dia_reservable('00000000-0000-0000-0000-0000000000b0', '2027-01-09 12:00+00'), '2027-01-17'::date,
  'y a las 06:00 sí');

-- ---------------------------------------------------------------------------
-- La generación pone cada clase en su día de Costa Rica.
-- ---------------------------------------------------------------------------

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre)
select ('00000000-0000-0000-0000-0000000a00' || x.n)::uuid, '00000000-0000-0000-0000-0000000000a0',
       ('00000000-0000-0000-0000-00000000a0' || x.n)::uuid, '{atleta}', 'activo', x.nombre
from (values ('01', 'Ana'), ('02', 'Eli')) as x(n, nombre);
insert into public.fichas_salud (miembro_id, gym_id) select id, gym_id from public.miembros;
insert into public.contactos_emergencia (gym_id, miembro_id, nombre, telefono)
select gym_id, id, 'Contacto', '88888888' from public.miembros;
insert into public.consentimientos (gym_id, miembro_id, tipo, version_documento)
select gym_id, id, 'descargo', privado.version_vigente('descargo') from public.miembros;

insert into public.tipos_clase (id, gym_id, nombre) values
  ('00000000-0000-0000-0000-00000000a0c1', '00000000-0000-0000-0000-0000000000a0', 'CrossFit');
insert into public.planes (id, gym_id, nombre, precio, tipo_limite, clases_por_semana, vigencia, vigencia_unidad) values
  ('00000000-0000-0000-0000-00000000a0d1', '00000000-0000-0000-0000-0000000000a0', 'Ilimitado', 35000, 'ilimitado', null, 30, 'dias'),
  ('00000000-0000-0000-0000-00000000a0d2', '00000000-0000-0000-0000-0000000000a0', 'Una', 15000, 'por_semana', 1, 30, 'dias');
insert into public.membresias (gym_id, miembro_id, plan_id, inicio) values
  ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-00000000a0d1',
   privado.hoy('00000000-0000-0000-0000-0000000000a0') - 1),
  ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-00000000a0d2',
   privado.hoy('00000000-0000-0000-0000-0000000000a0') - 1);

-- Sábado 23:00 y domingo 06:00: en UTC, los dos son domingo.
insert into public.plantillas_clase (id, gym_id, tipo_clase_id, dia_semana, hora_inicio, cupo) values
  ('00000000-0000-0000-0000-00000000a0a6', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0c1', 6, '23:00', 10),
  ('00000000-0000-0000-0000-00000000a0a7', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0c1', 7, '06:00', 10);

select is(
  (select count(*) from public.sesiones
   where plantilla_id = '00000000-0000-0000-0000-00000000a0a6'
     and (extract(isodow from fecha_local) <> 6
          or to_char(inicia_en at time zone 'America/Costa_Rica', 'HH24:MI') <> '23:00'
          or (inicia_en at time zone 'UTC')::date <> fecha_local + 1)),
  0::bigint,
  'la clase del sábado 23:00 queda el sábado en Costa Rica, aunque en UTC ya sea domingo'
);
select is(
  (select min(to_char(inicia_en at time zone 'UTC', 'HH24:MI')) from public.sesiones
   where plantilla_id = '00000000-0000-0000-0000-00000000a0a7'),
  '12:00',
  'la clase del domingo 06:00 en Costa Rica empieza a las 12:00 UTC'
);

-- Las dos de la semana que se puede reservar (D = el domingo de la ventana).
create temporary table d as select privado.ultimo_dia_reservable('00000000-0000-0000-0000-0000000000a0') as d;
create temporary table s as
  select (select id from public.sesiones where plantilla_id = '00000000-0000-0000-0000-00000000a0a6' and fecha_local = d.d - 1) as sabado,
         (select id from public.sesiones where plantilla_id = '00000000-0000-0000-0000-00000000a0a7' and fecha_local = d.d) as domingo
  from d;
grant select on s to authenticated;

select ok((select sabado is not null and domingo is not null from s), 'las dos clases de la ventana existen');

-- ---------------------------------------------------------------------------
-- Una por día y la semana, por el día de Costa Rica.
-- ---------------------------------------------------------------------------

set local role authenticated;

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select lives_ok($$ select public.reservar_clase((select sabado from s)) $$, 'reserva el sábado 23:00');
select lives_ok($$ select public.reservar_clase((select domingo from s)) $$,
  'y el domingo 06:00: son días distintos en Costa Rica, aunque el mismo en UTC');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a002","role":"authenticated"}', true);
select lives_ok($$ select public.reservar_clase((select sabado from s)) $$, 'con 1 por semana, reserva el sábado 23:00');
select throws_ok($$ select public.reservar_clase((select domingo from s)) $$,
  'P0001', 'Ya usaste las clases de tu plan esa semana',
  'y el domingo cuenta en la misma semana de lunes a domingo de Costa Rica');

-- ---------------------------------------------------------------------------
-- La app no puede mandar la hora.
-- ---------------------------------------------------------------------------

reset role;
select is(
  pg_get_function_identity_arguments('public.reservar_clase(uuid, uuid)'::regprocedure),
  'p_sesion_id uuid, p_miembro_id uuid',
  'reservar_clase no recibe ninguna hora: usa la del servidor'
);
select is(
  pg_get_function_identity_arguments('public.cancelar_reserva(uuid)'::regprocedure),
  'p_reserva_id uuid',
  'cancelar_reserva tampoco'
);

select * from finish();
rollback;
