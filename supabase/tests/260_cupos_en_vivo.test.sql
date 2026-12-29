-- F3-08: la base avisa por el canal privado del gym cuando cambian los lugares
-- de una sesión, y solo los miembros de ese gym pueden oírlo.
begin;
create extension if not exists pgtap with schema extensions;

select plan(8);

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-00000000a001', 'ana@a.test'),
  ('00000000-0000-0000-0000-00000000b099', 'admin@b.test');

insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre) values
  ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a001', '{atleta}', 'activo', 'Ana'),
  ('00000000-0000-0000-0000-0000000b0099', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b099', '{admin}', 'activo', 'Admin B');

insert into public.tipos_clase (id, gym_id, nombre) values
  ('00000000-0000-0000-0000-00000000a0c1', '00000000-0000-0000-0000-0000000000a0', 'CrossFit');
insert into public.planes (id, gym_id, nombre, precio, tipo_limite, vigencia, vigencia_unidad) values
  ('00000000-0000-0000-0000-00000000a0d1', '00000000-0000-0000-0000-0000000000a0', 'Ilimitado', 35000, 'ilimitado', 30, 'dias');
insert into public.membresias (id, gym_id, miembro_id, plan_id, inicio) values
  ('00000000-0000-0000-0000-00000000a0f1', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0001',
   '00000000-0000-0000-0000-00000000a0d1', privado.hoy('00000000-0000-0000-0000-0000000000a0'));
insert into public.sesiones (id, gym_id, tipo_clase_id, fecha_local, inicia_en, termina_en, cupo) values
  ('00000000-0000-0000-0000-00000000a0e1', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0c1',
   (now() + interval '2 days')::date, now() + interval '2 days', now() + interval '2 days 1 hour', 10);

-- Solo cuentan los mensajes de esta prueba.
delete from realtime.messages where topic like 'cupos:%';

-- ---------------------------------------------------------------------------
-- Los avisos
-- ---------------------------------------------------------------------------

insert into public.reservas (id, gym_id, sesion_id, miembro_id, membresia_id, fecha_local)
values ('00000000-0000-0000-0000-0000000f0001', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0e1',
        '00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-00000000a0f1', (now() + interval '2 days')::date);

select is(
  (select event || ' ' || (payload ->> 'sesion_id') || ' ' || private || ' ' || extension
   from realtime.messages where topic = 'cupos:00000000-0000-0000-0000-0000000000a0'),
  'cupos 00000000-0000-0000-0000-00000000a0e1 true broadcast',
  'una reserva nueva avisa por el canal privado del gym, con solo el id de la sesión'
);
select ok(
  (select not (payload ? 'miembro_id') from realtime.messages where topic = 'cupos:00000000-0000-0000-0000-0000000000a0'),
  'el aviso no dice quién reservó'
);

update public.reservas set estado = 'cancelada', cancelada_en = now() where id = '00000000-0000-0000-0000-0000000f0001';
select is((select count(*) from realtime.messages where topic like 'cupos:%'), 2::bigint, 'cancelar también avisa');

update public.reservas set checkin_en = now() where id = '00000000-0000-0000-0000-0000000f0001';
select is((select count(*) from realtime.messages where topic like 'cupos:%'), 2::bigint,
  'un cambio que no mueve los lugares no avisa');

update public.sesiones set cupo = 12 where id = '00000000-0000-0000-0000-00000000a0e1';
select is((select count(*) from realtime.messages where topic like 'cupos:%'), 3::bigint,
  'cambiar el cupo de la sesión avisa');

-- ---------------------------------------------------------------------------
-- Quién oye el canal
-- ---------------------------------------------------------------------------

set local role authenticated;

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select set_config('realtime.topic', 'cupos:00000000-0000-0000-0000-0000000000a0', true);
select is((select count(*) from realtime.messages), 3::bigint, 'el miembro oye el canal de su gym');

select set_config('realtime.topic', 'cupos:00000000-0000-0000-0000-0000000000b0', true);
select is((select count(*) from realtime.messages), 0::bigint, 'y no el de otro gym');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000b099","role":"authenticated"}', true);
select set_config('realtime.topic', 'cupos:00000000-0000-0000-0000-0000000000a0', true);
select is((select count(*) from realtime.messages), 0::bigint, 'el admin de otro gym no oye este canal');

select * from finish();
rollback;
