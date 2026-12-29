-- F3-05: cancelar_reserva(). Cancelar a tiempo devuelve la clase; después del
-- corte se rechaza.
--
-- Las reservas se crean directo (como superusuario) para probar solo la
-- cancelación, también en clases que ya no se podrían reservar.
begin;
create extension if not exists pgtap with schema extensions;

select plan(14);

-- ---------------------------------------------------------------------------
-- Datos
-- ---------------------------------------------------------------------------

insert into auth.users (id, email)
select ('00000000-0000-0000-0000-00000000a0' || n)::uuid, 'u' || n || '@a.test'
from unnest(array['01','02','03','04','98','99']) as n;
insert into auth.users (id, email) values ('00000000-0000-0000-0000-00000000b099', 'admin@b.test');

insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre)
select ('00000000-0000-0000-0000-0000000a00' || x.n)::uuid, '00000000-0000-0000-0000-0000000000a0',
       ('00000000-0000-0000-0000-00000000a0' || x.n)::uuid, x.roles::text[], 'activo', x.nombre
from (values
  ('01', '{atleta}', 'Ana'),   -- ilimitado
  ('02', '{atleta}', 'Fito'),  -- paquete
  ('03', '{atleta}', 'Leo'),   -- ilimitado
  ('04', '{atleta}', 'Mia'),   -- ilimitado, en lista de espera
  ('98', '{coach}', 'Coach'),
  ('99', '{admin}', 'Admin')
) as x(n, roles, nombre);
insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre) values
  ('00000000-0000-0000-0000-0000000b0099', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b099', '{admin}', 'activo', 'Admin B');

insert into public.tipos_clase (id, gym_id, nombre) values
  ('00000000-0000-0000-0000-00000000a0c1', '00000000-0000-0000-0000-0000000000a0', 'CrossFit');

insert into public.planes (id, gym_id, nombre, precio, tipo_limite, clases_por_semana, clases_paquete, vigencia, vigencia_unidad) values
  ('00000000-0000-0000-0000-00000000a0d1', '00000000-0000-0000-0000-0000000000a0', 'Ilimitado', 35000, 'ilimitado', null, null, 30, 'dias'),
  ('00000000-0000-0000-0000-00000000a0d3', '00000000-0000-0000-0000-0000000000a0', 'Diez', 30000, 'paquete', null, 10, 30, 'dias');

insert into public.membresias (gym_id, miembro_id, plan_id, inicio)
select '00000000-0000-0000-0000-0000000000a0', ('00000000-0000-0000-0000-0000000a00' || x.n)::uuid, x.plan::uuid,
       privado.hoy('00000000-0000-0000-0000-0000000000a0') - 1
from (values
  ('01', '00000000-0000-0000-0000-00000000a0d1'), ('02', '00000000-0000-0000-0000-00000000a0d3'),
  ('03', '00000000-0000-0000-0000-00000000a0d1'), ('04', '00000000-0000-0000-0000-00000000a0d1')
) as x(n, plan);
-- Fito ya usó 2 clases: la de s1 y la de s2.
update public.membresias set clases_restantes = 8 where miembro_id = '00000000-0000-0000-0000-0000000a0002';

-- s1 empieza en 2 días, s2 en 10 minutos, s3 empezó hace 2 horas.
insert into public.sesiones (id, gym_id, tipo_clase_id, fecha_local, inicia_en, termina_en, cupo)
select ('00000000-0000-0000-0000-00000000a0e' || x.n)::uuid, '00000000-0000-0000-0000-0000000000a0',
       '00000000-0000-0000-0000-00000000a0c1', (now() + x.empieza)::date,
       now() + x.empieza, now() + x.empieza + interval '1 hour', 10
from (values ('1', interval '2 days'), ('2', interval '10 minutes'), ('3', interval '-2 hours')) as x(n, empieza);

-- Reservas: rNM = sesión N, miembro M.
insert into public.reservas (id, gym_id, sesion_id, miembro_id, membresia_id, fecha_local, estado, desconto_clase, en_espera_desde)
select ('00000000-0000-0000-0000-0000000f00' || x.s || x.m)::uuid, s.gym_id, s.id, m.miembro_id, m.id,
       s.fecha_local, x.estado, x.desconto, case when x.estado = 'en_espera' then now() end
from (values
  ('1', '1', 'reservada', false), ('1', '2', 'reservada', true), ('1', '3', 'reservada', false),
  ('2', '1', 'reservada', false), ('2', '2', 'reservada', true), ('2', '4', 'en_espera', false),
  ('3', '3', 'asistio', false)
) as x(s, m, estado, desconto)
join public.sesiones s on s.id = ('00000000-0000-0000-0000-00000000a0e' || x.s)::uuid
join public.membresias m on m.miembro_id = ('00000000-0000-0000-0000-0000000a000' || x.m)::uuid;

set local role authenticated;

-- ---------------------------------------------------------------------------
-- El atleta cancela a tiempo
-- ---------------------------------------------------------------------------

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
do $$ begin perform public.cancelar_reserva('00000000-0000-0000-0000-0000000f0011'); end $$;
select is(
  (select estado || ' ' || (cancelada_por = miembro_id) || ' ' || (cancelada_en is not null)
   from public.reservas where id = '00000000-0000-0000-0000-0000000f0011'),
  'cancelada true true',
  'el atleta cancela su reserva a tiempo'
);
select lives_ok($$ select public.cancelar_reserva('00000000-0000-0000-0000-0000000f0011') $$,
  'cancelar dos veces no falla');
select is(
  (select ocupados from public.cupos_sesiones('00000000-0000-0000-0000-0000000000a0', (now() + interval '2 days')::date, (now() + interval '2 days')::date)
   where sesion_id = '00000000-0000-0000-0000-00000000a0e1'),
  2, 'el lugar queda libre'
);
select throws_ok($$ select public.cancelar_reserva('00000000-0000-0000-0000-0000000f0013') $$,
  '42501', null, 'un atleta no cancela la reserva de otro');
select throws_ok($$ select public.cancelar_reserva('00000000-0000-0000-0000-0000000f0021') $$,
  'P0001', 'Ya no se puede cancelar: faltan menos de 15 minutos para la clase',
  'después del corte se rechaza');

-- ---------------------------------------------------------------------------
-- Paquete: la clase vuelve
-- ---------------------------------------------------------------------------

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a002","role":"authenticated"}', true);
do $$ begin perform public.cancelar_reserva('00000000-0000-0000-0000-0000000f0012'); end $$;
do $$ begin perform public.cancelar_reserva('00000000-0000-0000-0000-0000000f0012'); end $$;
select is(
  (select clases_restantes from public.membresias where miembro_id = '00000000-0000-0000-0000-0000000a0002'),
  9, 'cancelar a tiempo devuelve una clase al paquete, una sola vez'
);
select throws_ok($$ select public.cancelar_reserva('00000000-0000-0000-0000-0000000f0022') $$,
  'P0001', 'Ya no se puede cancelar: faltan menos de 15 minutos para la clase',
  'después del corte el paquete tampoco cancela');
select is(
  (select clases_restantes from public.membresias where miembro_id = '00000000-0000-0000-0000-0000000a0002'),
  9, 'y no se devuelve la clase'
);

-- ---------------------------------------------------------------------------
-- Lista de espera y clases pasadas
-- ---------------------------------------------------------------------------

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a004","role":"authenticated"}', true);
select lives_ok($$ select public.cancelar_reserva('00000000-0000-0000-0000-0000000f0024') $$,
  'un lugar en la lista de espera se suelta hasta que empiece la clase');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a003","role":"authenticated"}', true);
select throws_ok($$ select public.cancelar_reserva('00000000-0000-0000-0000-0000000f0033') $$,
  'P0001', 'Esta reserva ya no se puede cancelar', 'una clase con asistencia no se cancela');

-- ---------------------------------------------------------------------------
-- A nombre del atleta
-- ---------------------------------------------------------------------------

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a098","role":"authenticated"}', true);
do $$ begin perform public.cancelar_reserva('00000000-0000-0000-0000-0000000f0013'); end $$;
select is(
  (select estado || ' ' || (cancelada_por = '00000000-0000-0000-0000-0000000a0098')
   from public.reservas where id = '00000000-0000-0000-0000-0000000f0013'),
  'cancelada true',
  'el coach cancela a nombre del atleta y queda quién lo hizo'
);
select throws_ok($$ select public.cancelar_reserva('00000000-0000-0000-0000-0000000f0021') $$,
  'P0001', 'Ya no se puede cancelar: faltan menos de 15 minutos para la clase',
  'el coach sigue las mismas reglas');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000b099","role":"authenticated"}', true);
select throws_ok($$ select public.cancelar_reserva('00000000-0000-0000-0000-0000000f0021') $$,
  '42501', null, 'el admin de otro gym no cancela aquí');

reset role;
select is(
  (select string_agg(accion, ', ') from public.auditoria where tabla = 'reservas'),
  'cancelar_a_nombre',
  'cancelar a nombre de otro queda en la auditoría; el atleta que cancela lo suyo no'
);

select * from finish();
rollback;
