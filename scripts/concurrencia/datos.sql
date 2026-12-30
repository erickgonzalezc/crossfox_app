-- F5-10: datos para las pruebas de concurrencia. A diferencia de las pruebas
-- pgTAP, quedan guardados (hacen falta dos conexiones que los vean); corren
-- solo en la base temporal del CI.
--
-- Escenario 1, misma clase: s1 (mañana, cupo 2) la tienen Ana y Beto; esperan
-- Caro y Dani. Ana y Beto cancelan a la vez.
-- Escenario 2, dos clases del mismo día: s2 la tiene Eli, s3 la tiene Fito,
-- ambas con un lugar (pasado mañana). Gabi espera en las dos; Hugo espera en
-- s3 detrás de Gabi. Eli y Fito cancelan a la vez.
insert into auth.users (id, email)
select ('00000000-0000-0000-0000-00000000c0' || n)::uuid, 'c' || n || '@concurrencia.test'
from unnest(array['01','02','03','04','05','06','07','08']) as n;

insert into public.gyms (id, nombre, slug) values ('00000000-0000-0000-0000-0000000000c0', 'Gym concurrencia', 'gym-concurrencia');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre)
select ('00000000-0000-0000-0000-0000000c00' || x.n)::uuid, '00000000-0000-0000-0000-0000000000c0',
       ('00000000-0000-0000-0000-00000000c0' || x.n)::uuid, '{atleta}', 'activo', x.nombre
from (values ('01', 'Ana'), ('02', 'Beto'), ('03', 'Caro'), ('04', 'Dani'),
             ('05', 'Eli'), ('06', 'Fito'), ('07', 'Gabi'), ('08', 'Hugo')) as x(n, nombre);

insert into public.fichas_salud (miembro_id, gym_id) select id, gym_id from public.miembros where gym_id = '00000000-0000-0000-0000-0000000000c0';
insert into public.contactos_emergencia (gym_id, miembro_id, nombre, telefono)
select gym_id, id, 'Contacto', '88888888' from public.miembros where gym_id = '00000000-0000-0000-0000-0000000000c0';
insert into public.consentimientos (gym_id, miembro_id, tipo, version_documento)
select gym_id, id, 'descargo', privado.version_vigente('descargo') from public.miembros
where gym_id = '00000000-0000-0000-0000-0000000000c0';

insert into public.tipos_clase (id, gym_id, nombre) values
  ('00000000-0000-0000-0000-00000000c0c1', '00000000-0000-0000-0000-0000000000c0', 'CrossFit');
insert into public.planes (id, gym_id, nombre, precio, tipo_limite, clases_por_semana, clases_paquete, vigencia, vigencia_unidad) values
  ('00000000-0000-0000-0000-00000000c0d1', '00000000-0000-0000-0000-0000000000c0', 'Ilimitado', 35000, 'ilimitado', null, null, 30, 'dias');
insert into public.membresias (gym_id, miembro_id, plan_id, inicio)
select gym_id, id, '00000000-0000-0000-0000-00000000c0d1', privado.hoy(gym_id) - 1
from public.miembros where gym_id = '00000000-0000-0000-0000-0000000000c0';

insert into public.sesiones (id, gym_id, tipo_clase_id, fecha_local, inicia_en, termina_en, cupo)
select ('00000000-0000-0000-0000-00000000c0e' || x.n)::uuid, '00000000-0000-0000-0000-0000000000c0',
       '00000000-0000-0000-0000-00000000c0c1', privado.hoy('00000000-0000-0000-0000-0000000000c0') + x.dia,
       now() + make_interval(days => x.dia, hours => x.hora), now() + make_interval(days => x.dia, hours => x.hora + 1), x.cupo
from (values ('1', 1, 0, 2), ('2', 2, 0, 1), ('3', 2, 1, 1)) as x(n, dia, hora, cupo);

-- Reservas: id f0<sesión><miembro>. La hora de llegada a la fila da el orden.
insert into public.reservas (id, gym_id, sesion_id, miembro_id, membresia_id, fecha_local, estado, en_espera_desde)
select ('00000000-0000-0000-0000-0000000f00' || x.s || x.m)::uuid, s.gym_id, s.id, m.miembro_id, m.id,
       s.fecha_local, x.estado, case when x.estado = 'en_espera' then now() + make_interval(secs => x.orden) end
from (values
  ('1', '1', 'reservada', 0), ('1', '2', 'reservada', 0), ('1', '3', 'en_espera', 1), ('1', '4', 'en_espera', 2),
  ('2', '5', 'reservada', 0), ('2', '7', 'en_espera', 1),
  ('3', '6', 'reservada', 0), ('3', '7', 'en_espera', 1), ('3', '8', 'en_espera', 2)
) as x(s, m, estado, orden)
join public.sesiones s on s.id = ('00000000-0000-0000-0000-00000000c0e' || x.s)::uuid
join public.membresias m on m.miembro_id = ('00000000-0000-0000-0000-0000000c000' || x.m)::uuid;
