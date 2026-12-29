-- F3-07: con quién entreno. El atleta ve nombre, inicial del apellido y foto
-- de los inscritos de cualquier clase de su gym, y nada más.
begin;
create extension if not exists pgtap with schema extensions;

select plan(6);

insert into auth.users (id, email)
select ('00000000-0000-0000-0000-00000000a0' || n)::uuid, 'u' || n || '@a.test'
from unnest(array['01','02','03','04']) as n;
insert into auth.users (id, email) values ('00000000-0000-0000-0000-00000000b001', 'b@b.test');

insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre, apellidos, telefono, foto_path) values
  ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a001', '{atleta}', 'activo', 'Ana', 'Mora Solís', '88880001',
   '00000000-0000-0000-0000-0000000000a0/00000000-0000-0000-0000-0000000a0001/f.jpg'),
  ('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a002', '{atleta}', 'activo', 'Beto', null, '88880002', null),
  ('00000000-0000-0000-0000-0000000a0003', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a003', '{atleta}', 'activo', 'Caro', 'Rojas', null, null),
  ('00000000-0000-0000-0000-0000000a0004', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a004', '{atleta}', 'pendiente', 'Dani', 'Vega', null, null),
  ('00000000-0000-0000-0000-0000000b0001', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b001', '{atleta}', 'activo', 'Eli', 'B', null, null);

insert into public.tipos_clase (id, gym_id, nombre) values
  ('00000000-0000-0000-0000-00000000a0c1', '00000000-0000-0000-0000-0000000000a0', 'CrossFit');
insert into public.sesiones (id, gym_id, tipo_clase_id, fecha_local, inicia_en, termina_en, cupo) values
  ('00000000-0000-0000-0000-00000000a0e1', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0c1',
   privado.hoy('00000000-0000-0000-0000-0000000000a0') + 1, now() + interval '1 day', now() + interval '1 day 1 hour', 10);

-- Ana y Beto reservaron; Caro canceló; Dani está en espera.
insert into public.reservas (gym_id, sesion_id, miembro_id, fecha_local, estado, cancelada_en, en_espera_desde, creado_en)
select '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0e1', ('00000000-0000-0000-0000-0000000a000' || x.m)::uuid,
       privado.hoy('00000000-0000-0000-0000-0000000000a0') + 1, x.estado,
       case when x.estado = 'cancelada' then now() end, case when x.estado = 'en_espera' then now() end,
       now() + make_interval(secs => x.orden)
from (values ('1', 'reservada', 1), ('2', 'reservada', 2), ('3', 'cancelada', 3), ('4', 'en_espera', 4)) as x(m, estado, orden);

create temporary table f as select privado.hoy('00000000-0000-0000-0000-0000000000a0') as h;
grant select on f to authenticated;

set local role authenticated;

-- Caro (que no va) mira la clase.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a003","role":"authenticated"}', true);
create temporary table vista as
  select * from public.inscritos_sesiones('00000000-0000-0000-0000-0000000000a0',
    (select h from f), (select h + 7 from f));

select is(
  (select string_agg(nombre || ' ' || coalesce(inicial, '-'), ', ') from vista),
  'Ana M, Beto -',
  've quién va, en orden, con la inicial del apellido; sin quien canceló ni la lista de espera'
);
select is(
  (select foto_path from vista where nombre = 'Ana'),
  '00000000-0000-0000-0000-0000000000a0/00000000-0000-0000-0000-0000000a0001/f.jpg',
  'y la ruta de la foto'
);
select ok((select bool_and(not soy_yo) from vista), 'no está en la clase');
select is(
  (select array_agg(column_name::text order by ordinal_position) from information_schema.columns
   where table_name = 'vista'),
  array['sesion_id', 'nombre', 'inicial', 'foto_path', 'soy_yo'],
  'no devuelve ni el teléfono ni el apellido completo'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select ok(
  (select soy_yo from public.inscritos_sesiones('00000000-0000-0000-0000-0000000000a0',
     (select h from f), (select h + 7 from f))
   where nombre = 'Ana'),
  'quien va se reconoce en la lista'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000b001","role":"authenticated"}', true);
select is(
  (select count(*) from public.inscritos_sesiones('00000000-0000-0000-0000-0000000000a0', (select h from f), (select h + 7 from f))),
  0::bigint, 'alguien de otro gym no ve nada'
);

select * from finish();
rollback;
