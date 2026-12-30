-- F5-08: la lista de espera cierra con las reservas, 15 minutos antes de la
-- clase (el corte del gym). Criterio del plan: después del corte no se
-- promueve a nadie.
begin;
create extension if not exists pgtap with schema extensions;

select plan(10);

insert into auth.users (id, email)
select ('00000000-0000-0000-0000-00000000a0' || n)::uuid, 'u' || n || '@a.test'
from unnest(array['01','02','03']) as n;

insert into public.gyms (id, nombre, slug) values ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre)
select ('00000000-0000-0000-0000-0000000a00' || x.n)::uuid, '00000000-0000-0000-0000-0000000000a0',
       ('00000000-0000-0000-0000-00000000a0' || x.n)::uuid, '{atleta}', 'activo', x.nombre
from (values ('01', 'Ana'), ('02', 'Beto'), ('03', 'Caro')) as x(n, nombre);

insert into public.fichas_salud (miembro_id, gym_id) select id, gym_id from public.miembros;
insert into public.contactos_emergencia (gym_id, miembro_id, nombre, telefono)
select gym_id, id, 'Contacto', '88888888' from public.miembros;
insert into public.consentimientos (gym_id, miembro_id, tipo, version_documento)
select gym_id, id, 'descargo', privado.version_vigente('descargo') from public.miembros;

insert into public.tipos_clase (id, gym_id, nombre) values
  ('00000000-0000-0000-0000-00000000a0c1', '00000000-0000-0000-0000-0000000000a0', 'CrossFit');
insert into public.planes (id, gym_id, nombre, precio, tipo_limite, clases_por_semana, clases_paquete, vigencia, vigencia_unidad) values
  ('00000000-0000-0000-0000-00000000a0d1', '00000000-0000-0000-0000-0000000000a0', 'Ilimitado', 35000, 'ilimitado', null, null, 30, 'dias');
insert into public.membresias (gym_id, miembro_id, plan_id, inicio)
select gym_id, id, '00000000-0000-0000-0000-00000000a0d1', privado.hoy(gym_id) - 1 from public.miembros;

-- s1 empieza en 10 minutos (ya pasó el corte de 15) con un lugar; s2 fue hace 3 horas.
insert into public.sesiones (id, gym_id, tipo_clase_id, fecha_local, inicia_en, termina_en, cupo)
select ('00000000-0000-0000-0000-00000000a0e' || x.n)::uuid, '00000000-0000-0000-0000-0000000000a0',
       '00000000-0000-0000-0000-00000000a0c1', ((now() + x.empieza) at time zone 'America/Costa_Rica')::date,
       now() + x.empieza, now() + x.empieza + interval '1 hour', 1
from (values ('1', interval '10 minutes'), ('2', interval '-3 hours')) as x(n, empieza);

-- En s1, Ana reservó y Beto espera. En s2, Caro se quedó esperando.
insert into public.reservas (id, gym_id, sesion_id, miembro_id, membresia_id, fecha_local, estado, en_espera_desde)
select ('00000000-0000-0000-0000-0000000f00' || x.s || x.m)::uuid, s.gym_id, s.id, m.miembro_id, m.id,
       s.fecha_local, x.estado, case when x.estado = 'en_espera' then now() end
from (values ('1', '1', 'reservada'), ('1', '2', 'en_espera'), ('2', '3', 'en_espera')) as x(s, m, estado)
join public.sesiones s on s.id = ('00000000-0000-0000-0000-00000000a0e' || x.s)::uuid
join public.membresias m on m.miembro_id = ('00000000-0000-0000-0000-0000000a000' || x.m)::uuid;

-- Después del corte, ni subir el cupo ni que se libere un lugar promueven.
update public.sesiones set cupo = 2 where id = '00000000-0000-0000-0000-00000000a0e1';
select is((select estado from public.reservas where id = '00000000-0000-0000-0000-0000000f0012'), 'en_espera',
  'después del corte, subir el cupo no promueve a nadie');
update public.reservas set estado = 'cancelada', cancelada_en = now() where id = '00000000-0000-0000-0000-0000000f0011';
select is((select estado from public.reservas where id = '00000000-0000-0000-0000-0000000f0012'), 'en_espera',
  'ni que se libere un lugar');
select is(privado.promover_lista('00000000-0000-0000-0000-00000000a0e1'), 0, 'la promoción no corre después del corte');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a002","role":"authenticated"}', true);
select throws_ok($$ select public.reservar_clase('00000000-0000-0000-0000-00000000a0e1') $$,
  'P0001', 'Las reservas de esta clase ya cerraron', 'Beto tampoco puede tomar el lugar libre: la lista cerró');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a003","role":"authenticated"}', true);
select throws_ok($$ select public.unirse_lista_espera('00000000-0000-0000-0000-00000000a0e1') $$,
  'P0001', 'Las reservas de esta clase ya cerraron', 'nadie entra a una lista cerrada');
reset role;

-- Quien se quedó esperando no sale como no-show ni gasta nada.
select is(privado.marcar_no_shows(), 0, 'el no-show automático no toca la lista de espera');
select is((select estado from public.reservas where id = '00000000-0000-0000-0000-0000000f0023'), 'en_espera',
  'Caro se quedó en la lista, sin falta');
select is((select count(*) from public.penalizaciones)::int, 0, 'y sin penalización');

-- El corte es el del gym: con 5 minutos, la clase de dentro de 10 sigue abierta.
update public.gyms set configuracion = '{"corte_reserva_min": 5}' where id = '00000000-0000-0000-0000-0000000000a0';
select is(privado.promover_lista('00000000-0000-0000-0000-00000000a0e1'), 1, 'con un corte de 5 minutos, sí se promueve');
select is((select estado || '|' || origen from public.reservas where id = '00000000-0000-0000-0000-0000000f0012'),
  'reservada|lista_espera', 'Beto pasa a reservado');

select * from finish();
rollback;
