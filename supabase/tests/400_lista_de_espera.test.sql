-- F5-06: lista de espera, unirse y salir cuando la clase está llena. Es
-- opcional: reservar otra clase de ese día con lugar saca al atleta de la lista.
begin;
create extension if not exists pgtap with schema extensions;

select plan(18);

insert into auth.users (id, email)
select ('00000000-0000-0000-0000-00000000a0' || n)::uuid, 'u' || n || '@a.test'
from unnest(array['01','02','03','04']) as n;

insert into public.gyms (id, nombre, slug) values ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre)
select ('00000000-0000-0000-0000-0000000a00' || x.n)::uuid, '00000000-0000-0000-0000-0000000000a0',
       ('00000000-0000-0000-0000-00000000a0' || x.n)::uuid, '{atleta}', 'activo', x.nombre
from (values ('01', 'Ana'), ('02', 'Beto'), ('03', 'Caro'), ('04', 'Dani')) as x(n, nombre);

insert into public.fichas_salud (miembro_id, gym_id) select id, gym_id from public.miembros;
insert into public.contactos_emergencia (gym_id, miembro_id, nombre, telefono)
select gym_id, id, 'Contacto', '88888888' from public.miembros;
insert into public.consentimientos (gym_id, miembro_id, tipo, version_documento)
select gym_id, id, 'descargo', privado.version_vigente('descargo') from public.miembros;

insert into public.tipos_clase (id, gym_id, nombre) values
  ('00000000-0000-0000-0000-00000000a0c1', '00000000-0000-0000-0000-0000000000a0', 'CrossFit');

insert into public.planes (id, gym_id, nombre, precio, tipo_limite, clases_por_semana, clases_paquete, vigencia, vigencia_unidad) values
  ('00000000-0000-0000-0000-00000000a0d1', '00000000-0000-0000-0000-0000000000a0', 'Ilimitado', 35000, 'ilimitado', null, null, 30, 'dias'),
  ('00000000-0000-0000-0000-00000000a0d3', '00000000-0000-0000-0000-0000000000a0', 'Diez', 30000, 'paquete', null, 10, 30, 'dias');

insert into public.membresias (gym_id, miembro_id, plan_id, inicio)
select '00000000-0000-0000-0000-0000000000a0', ('00000000-0000-0000-0000-0000000a00' || x.n)::uuid, x.plan::uuid,
       privado.hoy('00000000-0000-0000-0000-0000000000a0') - 1
from (values ('01', '00000000-0000-0000-0000-00000000a0d1'), ('02', '00000000-0000-0000-0000-00000000a0d1'),
             ('03', '00000000-0000-0000-0000-00000000a0d1'), ('04', '00000000-0000-0000-0000-00000000a0d3')) as x(n, plan);
-- Dani ya usó todo su paquete.
update public.membresias set clases_restantes = 0 where miembro_id = '00000000-0000-0000-0000-0000000a0004';

-- Mañana: s1 con un solo lugar y s2, una hora después, con 5.
insert into public.sesiones (id, gym_id, tipo_clase_id, fecha_local, inicia_en, termina_en, cupo)
select ('00000000-0000-0000-0000-00000000a0e' || x.n)::uuid, '00000000-0000-0000-0000-0000000000a0',
       '00000000-0000-0000-0000-00000000a0c1', privado.hoy('00000000-0000-0000-0000-0000000000a0') + 1,
       now() + interval '1 day' + x.desfase, now() + interval '1 day' + x.desfase + interval '1 hour', x.cupo
from (values ('1', interval '0 hours', 1), ('2', interval '1 hour', 5)) as x(n, desfase, cupo);

create temp table ids (nombre text primary key, id uuid);
grant select, insert on ids to authenticated;

set local role authenticated;

-- Ana toma el único lugar de s1.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select lives_ok($$ select public.reservar_clase('00000000-0000-0000-0000-00000000a0e1') $$, 'Ana reserva el último lugar');
select throws_ok($$ select public.unirse_lista_espera('00000000-0000-0000-0000-00000000a0e1') $$,
  'P0001', 'Ya tienes esta clase reservada', 'quien ya reservó no entra a la lista');

-- Beto: con lugar se reserva; llena, a la lista.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a002","role":"authenticated"}', true);
select throws_ok($$ select public.unirse_lista_espera('00000000-0000-0000-0000-00000000a0e2') $$,
  'P0001', 'Todavía hay lugar: reserva la clase', 'con lugar no hay lista de espera');
select throws_ok($$ select public.reservar_clase('00000000-0000-0000-0000-00000000a0e1') $$,
  'P0001', 'La clase está llena', 'la clase llena no se reserva');
insert into ids values ('beto', public.unirse_lista_espera('00000000-0000-0000-0000-00000000a0e1'));
select is((select estado || '|' || desconto_clase from public.reservas where id = (select id from ids where nombre = 'beto')),
  'en_espera|false', 'Beto queda en la lista, sin descontar nada');
select is(public.unirse_lista_espera('00000000-0000-0000-0000-00000000a0e1'), (select id from ids where nombre = 'beto'),
  'un segundo clic no duplica');

-- Caro también; cada uno ve su lugar, no quiénes son.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a003","role":"authenticated"}', true);
insert into ids values ('caro', public.unirse_lista_espera('00000000-0000-0000-0000-00000000a0e1'));
select is(
  (select en_espera || '|' || mi_lugar from public.lista_espera_sesiones('00000000-0000-0000-0000-0000000000a0',
     privado.hoy('00000000-0000-0000-0000-0000000000a0'), privado.hoy('00000000-0000-0000-0000-0000000000a0') + 7)
   where sesion_id = '00000000-0000-0000-0000-00000000a0e1'),
  '2|2', 'Caro ve que son 2 y que ella va segunda'
);
select is((select count(*) from public.reservas where estado = 'en_espera')::int, 1, 'y solo ve su propia reserva');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a002","role":"authenticated"}', true);
select is(
  (select mi_lugar from public.lista_espera_sesiones('00000000-0000-0000-0000-0000000000a0',
     privado.hoy('00000000-0000-0000-0000-0000000000a0'), privado.hoy('00000000-0000-0000-0000-0000000000a0') + 7)
   where sesion_id = '00000000-0000-0000-0000-00000000a0e1'),
  1, 'Beto va primero'
);
select is(
  (select ocupados from public.cupos_sesiones('00000000-0000-0000-0000-0000000000a0',
     privado.hoy('00000000-0000-0000-0000-0000000000a0'), privado.hoy('00000000-0000-0000-0000-0000000000a0') + 7)
   where sesion_id = '00000000-0000-0000-0000-00000000a0e1'),
  1, 'la lista de espera no ocupa cupo'
);

-- Las reglas del plan valen igual que al reservar.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a004","role":"authenticated"}', true);
select throws_ok($$ select public.unirse_lista_espera('00000000-0000-0000-0000-00000000a0e1') $$,
  'P0001', 'No te quedan clases en el paquete', 'sin clases en el paquete no entra a la lista');

-- Es opcional: Beto reserva s2, que tiene lugar, y sale solo de la lista de s1.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a002","role":"authenticated"}', true);
select lives_ok($$ select public.reservar_clase('00000000-0000-0000-0000-00000000a0e2') $$,
  'Beto, en la lista de s1, reserva s2 que sí tiene lugar');
select is((select estado from public.reservas where id = (select id from ids where nombre = 'beto')), 'cancelada',
  'y sale solo de la lista de espera de s1');
select is((select count(*) from public.reservas where estado = 'reservada')::int, 1, 'queda con una sola clase ese día');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a003","role":"authenticated"}', true);
select is(
  (select mi_lugar from public.lista_espera_sesiones('00000000-0000-0000-0000-0000000000a0',
     privado.hoy('00000000-0000-0000-0000-0000000000a0'), privado.hoy('00000000-0000-0000-0000-0000000000a0') + 7)
   where sesion_id = '00000000-0000-0000-0000-00000000a0e1'),
  1, 'Caro sube al primer lugar'
);

-- Salir de la lista y volver a entrar.
select lives_ok($$ select public.cancelar_reserva((select id from ids where nombre = 'caro')) $$, 'Caro sale de la lista');
select is((select estado from public.reservas where id = (select id from ids where nombre = 'caro')), 'cancelada',
  'su lugar queda cancelado');
select is(public.unirse_lista_espera('00000000-0000-0000-0000-00000000a0e1'), (select id from ids where nombre = 'caro'),
  'y puede volver a la lista');

select * from finish();
rollback;
