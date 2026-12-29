-- F3-04: reservar_clase() con todas las reglas, y lo que cambia al cancelar
-- una sesión o cambiar la plantilla cuando ya hay reservas.
--
-- Las fechas salen del último día reservable (D, siempre un domingo): D-2, D-1
-- y D caen en la misma semana y dentro de la ventana, el día que sea. El corte
-- se prueba con la hora de inicio (inicia_en), que es independiente.
begin;
create extension if not exists pgtap with schema extensions;

select plan(32);

-- ---------------------------------------------------------------------------
-- Datos
-- ---------------------------------------------------------------------------

insert into auth.users (id, email)
select ('00000000-0000-0000-0000-00000000a0' || n)::uuid, 'u' || n || '@a.test'
from unnest(array['01','02','03','04','05','06','07','08','09','10','11','12','98','99']) as n;
insert into auth.users (id, email) values ('00000000-0000-0000-0000-00000000b099', 'admin@b.test');

insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre)
select ('00000000-0000-0000-0000-0000000a00' || x.n)::uuid, '00000000-0000-0000-0000-0000000000a0',
       ('00000000-0000-0000-0000-00000000a0' || x.n)::uuid, x.roles::text[], x.estado, x.nombre
from (values
  ('01', '{atleta}', 'activo', 'Ana'),      -- ilimitado
  ('02', '{atleta}', 'pendiente', 'Beto'),  -- cuenta pendiente
  ('03', '{atleta}', 'activo', 'Caro'),     -- perfil incompleto
  ('04', '{atleta}', 'activo', 'Dani'),     -- sin plan
  ('05', '{atleta}', 'activo', 'Eli'),      -- 2 por semana
  ('06', '{atleta}', 'activo', 'Fito'),     -- paquete de 1 clase
  ('07', '{atleta}', 'activo', 'Gabi'),     -- plan solo de Open Gym
  ('08', '{atleta}', 'activo', 'Hugo'),     -- congelado
  ('09', '{atleta}', 'activo', 'Ivan'),     -- penalizado hoy
  ('10', '{atleta}', 'activo', 'Juan'),     -- ilimitado
  ('11', '{atleta}', 'activo', 'Leo'),      -- ilimitado
  ('12', '{atleta}', 'activo', 'Mia'),      -- ilimitado
  ('98', '{coach}', 'activo', 'Coach'),
  ('99', '{admin}', 'activo', 'Admin')
) as x(n, roles, estado, nombre);
insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre) values
  ('00000000-0000-0000-0000-0000000b0099', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b099', '{admin}', 'activo', 'Admin B');

-- Perfil completo para todos menos Caro.
insert into public.fichas_salud (miembro_id, gym_id)
select id, gym_id from public.miembros where gym_id = '00000000-0000-0000-0000-0000000000a0' and nombre <> 'Caro';
insert into public.contactos_emergencia (gym_id, miembro_id, nombre, telefono)
select gym_id, id, 'Contacto', '88888888' from public.miembros where gym_id = '00000000-0000-0000-0000-0000000000a0' and nombre <> 'Caro';
insert into public.consentimientos (gym_id, miembro_id, tipo, version_documento)
select gym_id, id, 'descargo', privado.version_vigente('descargo') from public.miembros
where gym_id = '00000000-0000-0000-0000-0000000000a0' and nombre <> 'Caro';

insert into public.tipos_clase (id, gym_id, nombre) values
  ('00000000-0000-0000-0000-00000000a0c1', '00000000-0000-0000-0000-0000000000a0', 'CrossFit'),
  ('00000000-0000-0000-0000-00000000a0c2', '00000000-0000-0000-0000-0000000000a0', 'Open Gym');

insert into public.planes (id, gym_id, nombre, precio, tipo_limite, clases_por_semana, clases_paquete, vigencia, vigencia_unidad) values
  ('00000000-0000-0000-0000-00000000a0d1', '00000000-0000-0000-0000-0000000000a0', 'Ilimitado', 35000, 'ilimitado', null, null, 30, 'dias'),
  ('00000000-0000-0000-0000-00000000a0d2', '00000000-0000-0000-0000-0000000000a0', 'Dos', 25000, 'por_semana', 2, null, 30, 'dias'),
  ('00000000-0000-0000-0000-00000000a0d3', '00000000-0000-0000-0000-0000000000a0', 'Una', 5000, 'paquete', null, 1, 30, 'dias'),
  ('00000000-0000-0000-0000-00000000a0d4', '00000000-0000-0000-0000-0000000000a0', 'Open', 15000, 'ilimitado', null, null, 30, 'dias');
insert into public.planes_tipos_clase (gym_id, plan_id, tipo_clase_id) values
  ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0d4', '00000000-0000-0000-0000-00000000a0c2');

insert into public.membresias (gym_id, miembro_id, plan_id, inicio)
select '00000000-0000-0000-0000-0000000000a0', ('00000000-0000-0000-0000-0000000a00' || x.n)::uuid, x.plan::uuid,
       privado.hoy('00000000-0000-0000-0000-0000000000a0') - 1
from (values
  ('01', '00000000-0000-0000-0000-00000000a0d1'), ('02', '00000000-0000-0000-0000-00000000a0d1'),
  ('03', '00000000-0000-0000-0000-00000000a0d1'), ('05', '00000000-0000-0000-0000-00000000a0d2'),
  ('06', '00000000-0000-0000-0000-00000000a0d3'), ('07', '00000000-0000-0000-0000-00000000a0d4'),
  ('08', '00000000-0000-0000-0000-00000000a0d1'), ('09', '00000000-0000-0000-0000-00000000a0d1'),
  ('10', '00000000-0000-0000-0000-00000000a0d1'), ('11', '00000000-0000-0000-0000-00000000a0d1'),
  ('12', '00000000-0000-0000-0000-00000000a0d1')
) as x(n, plan);

-- Hugo, congelado desde hoy; Ivan, con un no-show hoy.
insert into public.congelamientos (gym_id, membresia_id, miembro_id, inicio, dias, motivo)
select gym_id, id, miembro_id, privado.hoy(gym_id), 30, 'lesion'
from public.membresias where miembro_id = '00000000-0000-0000-0000-0000000a0008';
insert into public.penalizaciones (gym_id, miembro_id, fecha)
values ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0009',
        privado.hoy('00000000-0000-0000-0000-0000000000a0'));

create temporary table d as select privado.ultimo_dia_reservable('00000000-0000-0000-0000-0000000000a0') as d;
grant select on d to authenticated;

-- Sesiones: s1 CrossFit D (cupo 2), s2 Open Gym D, s3 CrossFit D-1 (cupo 1),
-- s4 CrossFit D-2, s5 empieza en 10 minutos, s6 fuera de la ventana,
-- s7 cancelada, s8 CrossFit D-1 (cupo 5).
insert into public.sesiones (id, gym_id, tipo_clase_id, fecha_local, inicia_en, termina_en, cupo, estado, motivo_cancelacion, cancelada_en)
select ('00000000-0000-0000-0000-00000000a0e' || x.n)::uuid, '00000000-0000-0000-0000-0000000000a0', x.tipo::uuid,
       d.d + x.dia, now() + x.empieza, now() + x.empieza + interval '1 hour', x.cupo,
       x.estado, x.motivo, case when x.estado = 'cancelada' then now() end
from d, (values
  ('1', '00000000-0000-0000-0000-00000000a0c1', 0, interval '1 day', 2, 'programada', null),
  ('2', '00000000-0000-0000-0000-00000000a0c2', 0, interval '1 day 2 hours', 10, 'programada', null),
  ('3', '00000000-0000-0000-0000-00000000a0c1', -1, interval '1 day', 1, 'programada', null),
  ('4', '00000000-0000-0000-0000-00000000a0c1', -2, interval '1 day', 10, 'programada', null),
  ('5', '00000000-0000-0000-0000-00000000a0c1', 0, interval '10 minutes', 10, 'programada', null),
  ('6', '00000000-0000-0000-0000-00000000a0c1', 1, interval '1 day', 10, 'programada', null),
  ('7', '00000000-0000-0000-0000-00000000a0c1', 0, interval '1 day', 10, 'cancelada', 'Feriado'),
  ('8', '00000000-0000-0000-0000-00000000a0c1', -1, interval '1 day 3 hours', 5, 'programada', null)
) as x(n, tipo, dia, empieza, cupo, estado, motivo);

set local role authenticated;

-- ---------------------------------------------------------------------------
-- Reservar
-- ---------------------------------------------------------------------------

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
create temporary table r_ana as select public.reservar_clase('00000000-0000-0000-0000-00000000a0e1') as id;

select is(
  (select estado || ' ' || origen || ' ' || (reservada_por = miembro_id) || ' ' || (fecha_local = (select d from d))
   from public.reservas where id = (select id from r_ana)),
  'reservada atleta true true',
  'el atleta reserva su clase'
);
select throws_ok($$ select public.reservar_clase('00000000-0000-0000-0000-00000000a0e1') $$,
  'P0001', 'Ya tienes esta clase reservada', 'un segundo clic no duplica la reserva');
select throws_ok($$ select public.reservar_clase('00000000-0000-0000-0000-00000000a0e2') $$,
  'P0001', 'Ya tienes una clase ese día', 'una clase por día, de cualquier tipo');
select throws_ok($$ select public.reservar_clase('00000000-0000-0000-0000-00000000a0e5') $$,
  'P0001', 'Las reservas de esta clase ya cerraron', 'el corte es 15 minutos antes del inicio');
select throws_ok($$ select public.reservar_clase('00000000-0000-0000-0000-00000000a0e6') $$,
  'P0001', 'Esa semana todavía no abre', 'después de la ventana no se reserva');
select throws_ok($$ select public.reservar_clase('00000000-0000-0000-0000-00000000a0e7') $$,
  'P0001', 'La clase está cancelada', 'una sesión cancelada no se reserva');
select throws_ok($$ select public.reservar_clase('00000000-0000-0000-0000-00000000a0e4', '00000000-0000-0000-0000-0000000a0010') $$,
  '42501', null, 'un atleta no reserva a nombre de otro');

-- Las reglas de la cuenta y del plan.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a002","role":"authenticated"}', true);
select throws_ok($$ select public.reservar_clase('00000000-0000-0000-0000-00000000a0e4') $$,
  'P0001', 'La cuenta no está activa', 'una cuenta pendiente no reserva');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a003","role":"authenticated"}', true);
select throws_ok($$ select public.reservar_clase('00000000-0000-0000-0000-00000000a0e4') $$,
  'P0001', 'Falta completar el perfil', 'con el perfil incompleto no reserva');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a004","role":"authenticated"}', true);
select throws_ok($$ select public.reservar_clase('00000000-0000-0000-0000-00000000a0e4') $$,
  'P0001', 'No hay una membresía vigente para ese día', 'sin plan no reserva');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a007","role":"authenticated"}', true);
select throws_ok($$ select public.reservar_clase('00000000-0000-0000-0000-00000000a0e4') $$,
  'P0001', 'El plan no incluye este tipo de clase', 'el plan limita los tipos de clase');
select lives_ok($$ select public.reservar_clase('00000000-0000-0000-0000-00000000a0e2') $$,
  'y sí reserva el tipo que su plan permite');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a008","role":"authenticated"}', true);
select throws_ok($$ select public.reservar_clase('00000000-0000-0000-0000-00000000a0e4') $$,
  'P0001', 'La membresía está congelada ese día', 'con la membresía congelada no reserva');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a009","role":"authenticated"}', true);
select throws_ok($$ select public.reservar_clase('00000000-0000-0000-0000-00000000a0e4') $$,
  'P0001', 'Hoy no puedes reservar por una falta sin aviso', 'con un no-show hoy no reserva');

-- Límite semanal: 2 por semana (D-2, D-1 y D son de la misma semana).
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a005","role":"authenticated"}', true);
select lives_ok(
  $$ select public.reservar_clase('00000000-0000-0000-0000-00000000a0e4');
     select public.reservar_clase('00000000-0000-0000-0000-00000000a0e8') $$,
  'el plan de 2 por semana reserva dos clases'
);
select throws_ok($$ select public.reservar_clase('00000000-0000-0000-0000-00000000a0e1') $$,
  'P0001', 'Ya usaste las clases de tu plan esa semana', 'la tercera de la semana no');

-- Paquete: descuenta la clase.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a006","role":"authenticated"}', true);
select lives_ok($$ select public.reservar_clase('00000000-0000-0000-0000-00000000a0e4') $$, 'el paquete reserva');
reset role;
select is(
  (select clases_restantes from public.membresias where miembro_id = '00000000-0000-0000-0000-0000000a0006'),
  0, 'y se descuenta la clase del paquete'
);
set local role authenticated;
select throws_ok($$ select public.reservar_clase('00000000-0000-0000-0000-00000000a0e1') $$,
  'P0001', 'No te quedan clases en el paquete', 'sin clases en el paquete no reserva');

-- Cupo.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a010","role":"authenticated"}', true);
select lives_ok($$ select public.reservar_clase('00000000-0000-0000-0000-00000000a0e3') $$, 'toma el último lugar');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select throws_ok($$ select public.reservar_clase('00000000-0000-0000-0000-00000000a0e3') $$,
  'P0001', 'La clase está llena', 'sin cupo no reserva');

-- Lo que ve el atleta.
select is(
  (select ocupados || ' ' || mia from public.cupos_sesiones('00000000-0000-0000-0000-0000000000a0', (select d - 2 from d), (select d from d))
   where sesion_id = '00000000-0000-0000-0000-00000000a0e1'),
  '1 true',
  'el atleta ve los lugares ocupados y cuál es suya'
);
select is((select count(*) from public.reservas), 1::bigint, 'el atleta solo ve sus reservas');

-- ---------------------------------------------------------------------------
-- A nombre del atleta
-- ---------------------------------------------------------------------------

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a098","role":"authenticated"}', true);
create temporary table r_coach as
  select public.reservar_clase('00000000-0000-0000-0000-00000000a0e4', '00000000-0000-0000-0000-0000000a0011') as id;
select is(
  (select origen || ' ' || (reservada_por = '00000000-0000-0000-0000-0000000a0098') from public.reservas where id = (select id from r_coach)),
  'coach true',
  'el coach reserva a nombre del atleta y queda quién la hizo'
);
select throws_ok($$ select public.reservar_clase('00000000-0000-0000-0000-00000000a0e8', '00000000-0000-0000-0000-0000000a0004') $$,
  'P0001', 'No hay una membresía vigente para ese día', 'con las reglas del atleta, no las del coach');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000b099","role":"authenticated"}', true);
select throws_ok($$ select public.reservar_clase('00000000-0000-0000-0000-00000000a0e4', '00000000-0000-0000-0000-0000000a0012') $$,
  '42501', null, 'el admin de otro gym no reserva aquí');

-- ---------------------------------------------------------------------------
-- Cancelar la sesión libera las reservas y devuelve la clase
-- ---------------------------------------------------------------------------

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a099","role":"authenticated"}', true);
do $$ begin perform public.cancelar_sesion('00000000-0000-0000-0000-00000000a0e4', 'Se fue la luz'); end $$;
select is(
  (select string_agg(distinct estado, ',') from public.reservas where sesion_id = '00000000-0000-0000-0000-00000000a0e4'),
  'cancelada',
  'cancelar la sesión cancela sus reservas'
);
reset role;
select is(
  (select clases_restantes from public.membresias where miembro_id = '00000000-0000-0000-0000-0000000a0006'),
  1, 'y devuelve la clase al paquete'
);
select throws_ok(
  $$ insert into public.reservas (gym_id, sesion_id, miembro_id, membresia_id, fecha_local)
     select gym_id, '00000000-0000-0000-0000-00000000a0e2', miembro_id, membresia_id, fecha_local
     from public.reservas where id = (select id from r_ana) $$,
  '23505', null,
  'el índice impide dos reservas el mismo día aunque se salte la función'
);
select is(extract(isodow from (select d from d))::int, 7, 'la ventana termina un domingo');

-- ---------------------------------------------------------------------------
-- Cambiar la plantilla con reservas
-- ---------------------------------------------------------------------------

insert into public.plantillas_clase (id, gym_id, tipo_clase_id, dia_semana, hora_inicio, cupo)
select '00000000-0000-0000-0000-00000000a0a1', '00000000-0000-0000-0000-0000000000a0',
       '00000000-0000-0000-0000-00000000a0c1', 7, '23:00', 10;
create temporary table s_plantilla as
  select id from public.sesiones where plantilla_id = '00000000-0000-0000-0000-00000000a0a1'
  order by inicia_en limit 1;
grant select on s_plantilla to authenticated;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a012","role":"authenticated"}', true);
do $$ begin perform public.reservar_clase((select id from s_plantilla)); end $$;

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a099","role":"authenticated"}', true);
update public.plantillas_clase set hora_inicio = '22:00' where id = '00000000-0000-0000-0000-00000000a0a1';
select is(
  (select to_char(s.inicia_en at time zone 'America/Costa_Rica', 'HH24:MI') || ' ' || r.estado
   from public.sesiones s join public.reservas r on r.sesion_id = s.id
   where s.id = (select id from s_plantilla)),
  '22:00 reservada',
  'cambiar la hora del horario mueve la sesión con su reserva, no la borra'
);
update public.plantillas_clase set activa = false where id = '00000000-0000-0000-0000-00000000a0a1';
select is(
  (select s.estado || ' ' || r.estado
   from public.sesiones s join public.reservas r on r.sesion_id = s.id
   where s.id = (select id from s_plantilla)),
  'cancelada cancelada',
  'quitarla del horario cancela la sesión y libera la reserva'
);

select * from finish();
rollback;
