-- F3-02: las sesiones se generan solas desde las plantillas, 14 días adelante,
-- sin duplicarse, en la hora del gym.
begin;
create extension if not exists pgtap with schema extensions;

select plan(16);

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-00000000a001', 'atleta@a.test'),
  ('00000000-0000-0000-0000-00000000a008', 'coach@a.test'),
  ('00000000-0000-0000-0000-00000000a009', 'admin@a.test'),
  ('00000000-0000-0000-0000-00000000b009', 'admin@b.test');

insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre) values
  ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a001', '{atleta}', 'pendiente', 'Atleta'),
  ('00000000-0000-0000-0000-0000000a0008', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a008', '{coach}', 'activo', 'Coach'),
  ('00000000-0000-0000-0000-0000000a0009', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a009', '{admin}', 'activo', 'Admin'),
  ('00000000-0000-0000-0000-0000000b0009', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b009', '{admin}', 'activo', 'Admin B');

insert into public.tipos_clase (id, gym_id, nombre) values
  ('00000000-0000-0000-0000-00000000a0c1', '00000000-0000-0000-0000-0000000000a0', 'CrossFit');

-- Las clases caen mañana y los días de la semana que siguen, para que ninguna
-- haya empezado ya. En 14 días seguidos cada día de la semana sale dos veces.
create temporary table dia as
  select extract(isodow from privado.hoy('00000000-0000-0000-0000-0000000000a0') + 1)::smallint as manana,
         extract(isodow from privado.hoy('00000000-0000-0000-0000-0000000000a0') + 2)::smallint as pasado,
         privado.hoy('00000000-0000-0000-0000-0000000000a0') as hoy;
grant select on dia to authenticated;

insert into public.plantillas_clase (id, gym_id, tipo_clase_id, coach_id, dia_semana, hora_inicio, cupo, vigente_desde, vigente_hasta, activa)
select x.id::uuid, '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0c1', x.coach::uuid, x.dia, x.hora::time, 15, x.desde, x.hasta, x.activa
from dia, lateral (values
  -- Mañana a las 6:00, con coach.
  ('00000000-0000-0000-0000-00000000a0a1', '00000000-0000-0000-0000-0000000a0008', dia.manana, '06:00', dia.hoy, null::date, true),
  -- Pasado mañana a las 18:00.
  ('00000000-0000-0000-0000-00000000a0a2', null, dia.pasado, '18:00', dia.hoy, null::date, true),
  -- Empieza dentro de una semana: solo una sesión en la ventana.
  ('00000000-0000-0000-0000-00000000a0a3', null, dia.manana, '07:00', dia.hoy + 7, null::date, true),
  -- Desactivada y terminada: ninguna.
  ('00000000-0000-0000-0000-00000000a0a4', null, dia.manana, '08:00', dia.hoy, null::date, false),
  ('00000000-0000-0000-0000-00000000a0a5', null, dia.manana, '09:00', dia.hoy - 30, dia.hoy - 1, true)
) as x(id, coach, dia, hora, desde, hasta, activa);

-- ---------------------------------------------------------------------------
-- Generar
-- ---------------------------------------------------------------------------

select is(
  (select string_agg(right(plantilla_id::text, 2) || '=' || n, ', ' order by plantilla_id)
   from (select plantilla_id, count(*) as n from public.sesiones group by plantilla_id) x),
  'a1=2, a2=2, a3=1',
  'crear una plantilla crea sus sesiones de los próximos 14 días'
);
select is(privado.generar_sesiones(), 0, 'correr la tarea otra vez no duplica nada');

select is(
  (select to_char(inicia_en at time zone 'America/Costa_Rica', 'HH24:MI') || ' → ' ||
          to_char(termina_en at time zone 'America/Costa_Rica', 'HH24:MI')
   from public.sesiones where plantilla_id = '00000000-0000-0000-0000-00000000a0a1' order by inicia_en limit 1),
  '06:00 → 07:00',
  'la hora es la del gym y dura lo de la plantilla'
);
select is(
  (select fecha_local from public.sesiones where plantilla_id = '00000000-0000-0000-0000-00000000a0a1' order by inicia_en limit 1),
  (select hoy + 1 from dia),
  'la fecha es el día de la clase en Costa Rica'
);
select is(
  (select string_agg(coach_id::text || ':' || cupo, ',') from public.sesiones where plantilla_id = '00000000-0000-0000-0000-00000000a0a1' group by plantilla_id),
  '00000000-0000-0000-0000-0000000a0008:15,00000000-0000-0000-0000-0000000a0008:15',
  'cada sesión copia el coach y el cupo'
);

-- Una sesión que se borró por error vuelve con la tarea.
delete from public.sesiones where plantilla_id = '00000000-0000-0000-0000-00000000a0a2'
  and inicia_en = (select max(inicia_en) from public.sesiones where plantilla_id = '00000000-0000-0000-0000-00000000a0a2');
select is(privado.generar_sesiones(), 1, 'la tarea crea solo lo que falta');

-- ---------------------------------------------------------------------------
-- Cambiar la plantilla rehace sus sesiones futuras
-- ---------------------------------------------------------------------------

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a009","role":"authenticated"}', true);

update public.plantillas_clase set hora_inicio = '15:10', cupo = 20 where id = '00000000-0000-0000-0000-00000000a0a1';
select is(
  (select string_agg(distinct to_char(inicia_en at time zone 'America/Costa_Rica', 'HH24:MI') || ' cupo ' || cupo, ', ')
   from public.sesiones where plantilla_id = '00000000-0000-0000-0000-00000000a0a1'),
  '15:10 cupo 20',
  'corregir la hora o el cupo cambia las sesiones futuras'
);
select is(
  (select count(*) from public.sesiones where plantilla_id = '00000000-0000-0000-0000-00000000a0a1'),
  2::bigint,
  'y no deja las de la hora vieja'
);

update public.plantillas_clase set activa = false where id = '00000000-0000-0000-0000-00000000a0a2';
select is(
  (select count(*) from public.sesiones where plantilla_id = '00000000-0000-0000-0000-00000000a0a2'),
  0::bigint,
  'desactivar una plantilla quita sus sesiones futuras'
);

update public.plantillas_clase set vigente_hasta = (select hoy + 6 from dia) where id = '00000000-0000-0000-0000-00000000a0a1';
select is(
  (select count(*) from public.sesiones where plantilla_id = '00000000-0000-0000-0000-00000000a0a1'),
  1::bigint,
  'ponerle fin a una plantilla quita las sesiones después de esa fecha'
);

insert into public.plantillas_clase (gym_id, tipo_clase_id, dia_semana, hora_inicio, cupo)
select '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0c1', pasado, '12:00', 10 from dia;
select is(
  (select count(*) from public.sesiones s join public.plantillas_clase p on p.id = s.plantilla_id where p.hora_inicio = '12:00'),
  2::bigint,
  'una plantilla creada desde la app tiene sus sesiones en el momento'
);

-- ---------------------------------------------------------------------------
-- Acceso
-- ---------------------------------------------------------------------------

select throws_ok(
  $$ insert into public.sesiones (gym_id, tipo_clase_id, fecha_local, inicia_en, termina_en, cupo)
     values ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0c1', current_date, now(), now() + interval '1 hour', 10) $$,
  '42501', null,
  'nadie crea sesiones directo, ni el admin'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select is(
  (select count(*) from public.sesiones),
  4::bigint,
  'el atleta, aunque esté pendiente, ve las clases de su gym'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000b009","role":"authenticated"}', true);
select is((select count(*) from public.sesiones), 0::bigint, 'el admin de otro gym no las ve');

reset role;
select is(
  (select schedule from cron.job where jobname = 'generar-sesiones'),
  '5 6 * * *',
  'la tarea diaria está programada'
);
select is(
  (select count(*) from public.auditoria where tabla = 'sesiones'),
  0::bigint,
  'generar sesiones no llena la auditoría'
);

select * from finish();
rollback;
