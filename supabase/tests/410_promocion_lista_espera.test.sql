-- F5-07: al liberarse un cupo, el primero de la lista de espera pasa a
-- reservado, saltando a quien no pueda reservar.
begin;
create extension if not exists pgtap with schema extensions;

select plan(17);

insert into auth.users (id, email)
select ('00000000-0000-0000-0000-00000000a0' || n)::uuid, 'u' || n || '@a.test'
from unnest(array['01','02','03','04','05','06','07']) as n;

insert into public.gyms (id, nombre, slug) values ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre)
select ('00000000-0000-0000-0000-0000000a00' || x.n)::uuid, '00000000-0000-0000-0000-0000000000a0',
       ('00000000-0000-0000-0000-00000000a0' || x.n)::uuid, '{atleta}', 'activo', x.nombre
from (values ('01', 'Ana'), ('02', 'Beto'), ('03', 'Caro'), ('04', 'Dani'), ('05', 'Eli'), ('06', 'Fito'), ('07', 'Gabi'))
  as x(n, nombre);

insert into public.fichas_salud (miembro_id, gym_id) select id, gym_id from public.miembros;
insert into public.contactos_emergencia (gym_id, miembro_id, nombre, telefono)
select gym_id, id, 'Contacto', '88888888' from public.miembros;
insert into public.consentimientos (gym_id, miembro_id, tipo, version_documento)
select gym_id, id, 'descargo', privado.version_vigente('descargo') from public.miembros;

insert into public.tipos_clase (id, gym_id, nombre) values
  ('00000000-0000-0000-0000-00000000a0c1', '00000000-0000-0000-0000-0000000000a0', 'CrossFit');

insert into public.planes (id, gym_id, nombre, precio, tipo_limite, clases_por_semana, clases_paquete, vigencia, vigencia_unidad) values
  ('00000000-0000-0000-0000-00000000a0d1', '00000000-0000-0000-0000-0000000000a0', 'Ilimitado', 35000, 'ilimitado', null, null, 30, 'dias'),
  ('00000000-0000-0000-0000-00000000a0d3', '00000000-0000-0000-0000-0000000000a0', 'Cinco', 20000, 'paquete', null, 5, 30, 'dias');

-- Beto y Dani tienen paquete de 5; los demás, ilimitado.
insert into public.membresias (gym_id, miembro_id, plan_id, inicio)
select '00000000-0000-0000-0000-0000000000a0', m.id,
       case when m.nombre in ('Beto', 'Dani') then '00000000-0000-0000-0000-00000000a0d3'::uuid
            else '00000000-0000-0000-0000-00000000a0d1'::uuid end,
       privado.hoy('00000000-0000-0000-0000-0000000000a0') - 1
from public.miembros m;

-- Mañana: s1 y s2 con un lugar cada una. s3 empieza en 10 minutos (ya pasó el corte).
insert into public.sesiones (id, gym_id, tipo_clase_id, fecha_local, inicia_en, termina_en, cupo)
select ('00000000-0000-0000-0000-00000000a0e' || x.n)::uuid, '00000000-0000-0000-0000-0000000000a0',
       '00000000-0000-0000-0000-00000000a0c1', x.fecha, x.inicia, x.inicia + interval '1 hour', 1
from (values
  ('1', privado.hoy('00000000-0000-0000-0000-0000000000a0') + 1, now() + interval '1 day'),
  ('2', privado.hoy('00000000-0000-0000-0000-0000000000a0') + 1, now() + interval '1 day 1 hour'),
  ('3', ((now() + interval '10 minutes') at time zone 'America/Costa_Rica')::date, now() + interval '10 minutes')
) as x(n, fecha, inicia);

-- Quién está en cada clase.
create temp function pg_temp.como(p_n text) returns void language sql as $$
  select set_config('request.jwt.claims',
    format('{"sub":"00000000-0000-0000-0000-00000000a0%s","role":"authenticated"}', p_n), true);
$$;
create temp function pg_temp.estado(p_n text, p_s text) returns text language sql as $$
  select estado from public.reservas
  where miembro_id = ('00000000-0000-0000-0000-0000000a00' || p_n)::uuid
    and sesion_id = ('00000000-0000-0000-0000-00000000a0e' || p_s)::uuid;
$$;
grant execute on function pg_temp.como(text) to authenticated;

set local role authenticated;

-- s1: Ana reserva; Beto, Caro y Dani esperan, en ese orden. s2: Eli reserva y Dani también espera.
select pg_temp.como('01'); select public.reservar_clase('00000000-0000-0000-0000-00000000a0e1');
select pg_temp.como('05'); select public.reservar_clase('00000000-0000-0000-0000-00000000a0e2');
select pg_temp.como('02'); select public.unirse_lista_espera('00000000-0000-0000-0000-00000000a0e1');
select pg_temp.como('03'); select public.unirse_lista_espera('00000000-0000-0000-0000-00000000a0e1');
select pg_temp.como('04'); select public.unirse_lista_espera('00000000-0000-0000-0000-00000000a0e1');
select pg_temp.como('04'); select public.unirse_lista_espera('00000000-0000-0000-0000-00000000a0e2');
reset role;

-- Beto se quedó sin clases en el paquete mientras esperaba.
update public.membresias set clases_restantes = 0 where miembro_id = '00000000-0000-0000-0000-0000000a0002';

-- Ana cancela a tiempo: el lugar pasa a Caro, porque Beto ya no puede reservar.
set local role authenticated;
select pg_temp.como('01');
select lives_ok($$ select public.cancelar_reserva((select id from public.reservas
  where sesion_id = '00000000-0000-0000-0000-00000000a0e1')) $$, 'Ana cancela a tiempo');
reset role;
select is(pg_temp.estado('03', '1'), 'reservada', 'Caro pasa de la lista a reservada');
select is((select origen from public.reservas where miembro_id = '00000000-0000-0000-0000-0000000a0003'),
  'lista_espera', 'y su reserva dice que vino de la lista de espera');
select is(pg_temp.estado('02', '1'), 'en_espera', 'Beto, que no puede reservar, se salta y sigue en la fila');
select is(pg_temp.estado('04', '1'), 'en_espera', 'Dani sigue esperando');
select is((select count(*) from public.reservas
  where sesion_id = '00000000-0000-0000-0000-00000000a0e1' and estado = 'reservada')::int, 1, 'el cupo se respeta');
select is((select count(*) from public.auditoria where accion = 'promover_lista_espera')::int, 1,
  'la promoción queda en la auditoría');

-- Correrla otra vez no promueve a nadie más.
select is(privado.promover_lista('00000000-0000-0000-0000-00000000a0e1'), 0, 'sin cupo libre no promueve');

-- El admin sube el cupo a 3: pasa Dani (Beto se salta otra vez).
update public.sesiones set cupo = 3 where id = '00000000-0000-0000-0000-00000000a0e1';
select is(pg_temp.estado('04', '1'), 'reservada', 'al subir el cupo, Dani pasa a reservada');
select is((select clases_restantes from public.membresias where miembro_id = '00000000-0000-0000-0000-0000000a0004'), 4,
  'su paquete descuenta la clase');
select is(pg_temp.estado('04', '2'), 'cancelada', 'y sale de la lista de espera de s2, del mismo día');
select is(pg_temp.estado('02', '1'), 'en_espera', 'Beto sigue en la fila');
select is((select count(*) from public.reservas
  where sesion_id = '00000000-0000-0000-0000-00000000a0e1' and estado = 'reservada')::int, 2,
  'queda un lugar libre, porque nadie más puede tomarlo');

-- Beto recarga su paquete: el lugar libre no se llena solo (solo al liberarse uno),
-- pero puede reservarlo.
update public.membresias set clases_restantes = 5 where miembro_id = '00000000-0000-0000-0000-0000000a0002';
set local role authenticated;
select pg_temp.como('02');
select lives_ok($$ select public.reservar_clase('00000000-0000-0000-0000-00000000a0e1') $$,
  'Beto, en la fila, reserva el lugar libre');
reset role;
select is(pg_temp.estado('02', '1'), 'reservada', 'y queda reservado');

-- Pasado el corte ya no se promueve: no habría tiempo de avisar.
insert into public.reservas (gym_id, sesion_id, miembro_id, membresia_id, fecha_local, estado, en_espera_desde)
select s.gym_id, s.id, m.miembro_id, m.id, s.fecha_local, x.estado, case when x.estado = 'en_espera' then now() end
from (values ('06', 'reservada'), ('07', 'en_espera')) as x(n, estado)
join public.membresias m on m.miembro_id = ('00000000-0000-0000-0000-0000000a00' || x.n)::uuid
join public.sesiones s on s.id = '00000000-0000-0000-0000-00000000a0e3';
update public.reservas set estado = 'cancelada', cancelada_en = now()
where miembro_id = '00000000-0000-0000-0000-0000000a0006';
select is(pg_temp.estado('07', '3'), 'en_espera', 'después del corte, nadie pasa de la lista');

-- Nadie corre la promoción a mano.
set local role authenticated;
select throws_ok($$ select privado.promover_lista('00000000-0000-0000-0000-00000000a0e1') $$, '42501', null,
  'un usuario no corre la promoción');

select * from finish();
rollback;
