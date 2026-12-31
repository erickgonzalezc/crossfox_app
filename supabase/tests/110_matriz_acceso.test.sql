-- F1-10: pruebas de seguridad de la matriz de acceso (docs/reglas-de-acceso.md).
-- Criterio del plan: todas las pruebas de acceso pasan.
--
-- Dos partes:
--   1. Revisiones de estructura: qué permisos tiene cada rol de Postgres sobre
--      tablas y funciones. Si una migración nueva olvida un revoke, falla aquí.
--   2. Revisiones por persona: con datos en todas las tablas del gym A, cuántas
--      filas del gym A ve cada persona (atleta, coach, admin, inactivo y los
--      tres roles de otro gym). Recorre todas las tablas de public con gym_id,
--      así que una tabla nueva entra sola en la prueba.
begin;
create extension if not exists pgtap with schema extensions;

select plan(17);

-- ---------------------------------------------------------------------------
-- 1. Estructura
-- ---------------------------------------------------------------------------

select is_empty(
  $$
    select n.nspname || '.' || p.proname
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname in ('public', 'privado')
      and p.prosecdef
      and not exists (
        select 1 from unnest(coalesce(p.proconfig, '{}')) c where c like 'search\_path=%'
      )
  $$,
  'toda función security definer fija su search_path'
);

select is(
  (
    select string_agg(p.proname, ', ' order by p.proname)
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and has_function_privilege('anon', p.oid, 'execute')
  ),
  'codigo_registro_valido, gym_publico, invitacion_publica',
  'anon solo ejecuta las tres funciones públicas'
);

select is_empty(
  $$
    select p.proname
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'privado'
      and has_function_privilege('anon', p.oid, 'execute')
  $$,
  'anon no ejecuta ninguna función de privado'
);

select ok(
  not has_schema_privilege('anon', 'privado', 'usage'),
  'anon no puede usar el esquema privado'
);

select is_empty(
  $$
    select c.relname || ':' || priv
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    cross join unnest(array['select', 'insert', 'update', 'delete', 'truncate', 'references', 'trigger']) priv
    where n.nspname = 'public'
      and c.relkind in ('r', 'p', 'v', 'm')
      and (
        has_table_privilege('anon', c.oid, priv)
        or (priv in ('select', 'insert', 'update', 'references')
            and has_any_column_privilege('anon', c.oid, priv))
      )
  $$,
  'anon no tiene ningún permiso sobre las tablas de public'
);

-- Permisos de tabla completa de authenticated. Lo que no está aquí es por
-- columna (gyms, invitaciones, los update) o por función.
select is(
  (
    select string_agg(c.relname || ':' || priv, ', ' order by c.relname collate "C", priv)
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    cross join unnest(array['select', 'insert', 'update', 'delete', 'truncate', 'references', 'trigger']) priv
    where n.nspname = 'public'
      and c.relkind in ('r', 'p', 'v', 'm')
      and has_table_privilege('authenticated', c.oid, priv)
  ),
  'anuncios:select, auditoria:select, ciclos_programacion:delete, ciclos_programacion:insert, ciclos_programacion:select, congelamientos:select, consentimientos:select, contactos_emergencia:delete, '
  'contactos_emergencia:insert, contactos_emergencia:select, equipos:delete, equipos:insert, equipos:select, feriados:select, fichas_salud:insert, '
  'fichas_salud:select, invitados:select, membresias:select, metas:select, miembros:select, movimientos:delete, movimientos:insert, movimientos:select, notas_coach:select, pagos:select, penalizaciones:select, planes:select, planes_tipos_clase:delete, '
  'planes_tipos_clase:insert, planes_tipos_clase:select, plantillas_clase:select, records_personales:select, reservas:select, resultados:select, sesiones:select, solicitudes_datos:select, '
  'tipos_clase:select, wod_movimientos:delete, wod_movimientos:insert, wod_movimientos:select, wods:delete, wods:insert, wods:select',
  'authenticated solo tiene los permisos de tabla de la matriz'
);

select is(
  (
    select string_agg(attname, ', ' order by attname)
    from pg_attribute
    where attrelid = 'public.miembros'::regclass
      and attnum > 0
      and not attisdropped
      and has_column_privilege('authenticated', attrelid, attnum, 'update')
  ),
  'apellidos, fecha_nacimiento, foto_path, nombre, telefono',
  'nadie cambia sus roles ni su estado con un update directo'
);

select is_empty(
  $$ select id from storage.buckets where public $$,
  'ningún bucket de Storage es público'
);

-- ---------------------------------------------------------------------------
-- 2. Datos: gym A con todo lleno, gym B con sus tres roles
-- ---------------------------------------------------------------------------

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-00000000a001', 'atleta@a.test'),
  ('00000000-0000-0000-0000-00000000a002', 'coach@a.test'),
  ('00000000-0000-0000-0000-00000000a003', 'admin@a.test'),
  ('00000000-0000-0000-0000-00000000a004', 'exadmin@a.test'),
  ('00000000-0000-0000-0000-00000000b001', 'atleta@b.test'),
  ('00000000-0000-0000-0000-00000000b002', 'coach@b.test'),
  ('00000000-0000-0000-0000-00000000b003', 'admin@b.test');

insert into public.gyms (id, nombre, slug) values
  ('00000000-0000-0000-0000-0000000000a0', 'Gym A', 'gym-a'),
  ('00000000-0000-0000-0000-0000000000b0', 'Gym B', 'gym-b');

insert into public.miembros (id, gym_id, usuario_id, roles, estado, nombre) values
  ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a001', '{atleta}', 'activo', 'Atleta A'),
  ('00000000-0000-0000-0000-0000000a0002', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a002', '{coach}', 'activo', 'Coach A'),
  ('00000000-0000-0000-0000-0000000a0003', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a003', '{admin}', 'activo', 'Admin A'),
  ('00000000-0000-0000-0000-0000000a0004', '00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a004', '{admin,atleta}', 'inactivo', 'Exadmin A'),
  ('00000000-0000-0000-0000-0000000b0001', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b001', '{atleta}', 'activo', 'Atleta B'),
  ('00000000-0000-0000-0000-0000000b0002', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b002', '{coach}', 'activo', 'Coach B'),
  ('00000000-0000-0000-0000-0000000b0003', '00000000-0000-0000-0000-0000000000b0', '00000000-0000-0000-0000-00000000b003', '{admin}', 'activo', 'Admin B');

-- El atleta y el exadmin tienen datos propios en el gym A.
insert into public.consentimientos (gym_id, miembro_id, tipo, version_documento) values
  ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0001', 'descargo', privado.version_vigente('descargo')),
  ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0001', 'datos_salud', privado.version_vigente('datos_salud')),
  ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0004', 'descargo', privado.version_vigente('descargo'));

-- Deja una fila en auditoría (crear_ficha_salud).
insert into public.fichas_salud (miembro_id, gym_id, alergias) values
  ('00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-0000000000a0', 'Penicilina');

insert into public.contactos_emergencia (gym_id, miembro_id, nombre, telefono) values
  ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0001', 'Contacto del atleta', '8888-1111'),
  ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0004', 'Contacto del exadmin', '8888-2222');

insert into public.invitaciones (gym_id, correo, roles, token_hash, creada_por) values
  ('00000000-0000-0000-0000-0000000000a0', 'nuevo@a.test', '{coach}', 'hash-de-prueba', '00000000-0000-0000-0000-0000000a0003');

insert into public.solicitudes_datos (gym_id, miembro_id, tipo, estado, resuelta_en) values
  ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0001', 'exportar', 'resuelta', now());

-- Un tipo de clase, un plan activo que lo permite y uno desactivado. Los dos
-- planes dejan su fila en auditoría (crear_plan).
insert into public.tipos_clase (id, gym_id, nombre) values
  ('00000000-0000-0000-0000-00000000a0c1', '00000000-0000-0000-0000-0000000000a0', 'CrossFit');
insert into public.planes (id, gym_id, nombre, precio, tipo_limite, vigencia, activo) values
  ('00000000-0000-0000-0000-00000000a0d1', '00000000-0000-0000-0000-0000000000a0', 'Ilimitado', 35000, 'ilimitado', 1, true),
  ('00000000-0000-0000-0000-00000000a0d2', '00000000-0000-0000-0000-0000000000a0', 'Plan viejo', 30000, 'ilimitado', 1, false);
insert into public.planes_tipos_clase (gym_id, plan_id, tipo_clase_id) values
  ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-00000000a0d1', '00000000-0000-0000-0000-00000000a0c1');

-- La membresía del atleta (crear_membresia en auditoría).
insert into public.membresias (gym_id, miembro_id, plan_id, inicio) values
  ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-00000000a0d1', current_date);

insert into storage.objects (bucket_id, name) values
  ('fotos-perfil', '00000000-0000-0000-0000-0000000000a0/00000000-0000-0000-0000-0000000a0001/foto.jpg'),
  ('comprobantes', '00000000-0000-0000-0000-0000000000a0/00000000-0000-0000-0000-0000000a0001/pago.jpg');

-- Un pago reportado por el atleta, en revisión (reportar_pago en auditoría).
insert into public.pagos (gym_id, miembro_id, plan_id, monto, moneda, fecha_pago, metodo, comprobante_path) values
  ('00000000-0000-0000-0000-0000000000a0', '00000000-0000-0000-0000-0000000a0001', '00000000-0000-0000-0000-00000000a0d1',
   35000, 'CRC', current_date, 'sinpe', '00000000-0000-0000-0000-0000000000a0/00000000-0000-0000-0000-0000000a0001/pago.jpg');

-- Cuenta, con los permisos de quien llama (security invoker), las filas del
-- gym que ve en cada tabla de public con gym_id, en gyms, en las fotos y en los
-- comprobantes de pago.
-- Devuelve "tabla=filas" solo de las tablas donde ve algo.
create schema pruebas;
grant usage on schema pruebas to authenticated;

create function pruebas.filas_visibles(p_gym uuid)
returns text
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_tabla text;
  v_filas bigint;
  v_partes text[] := '{}';
begin
  for v_tabla in
    select c.relname
    from pg_catalog.pg_class c
    join pg_catalog.pg_namespace n on n.oid = c.relnamespace
    join pg_catalog.pg_attribute a on a.attrelid = c.oid
    where n.nspname = 'public'
      and c.relkind in ('r', 'p')
      and a.attname = 'gym_id'
      and not a.attisdropped
    order by c.relname
  loop
    begin
      execute format('select count(*) from public.%I where gym_id = $1', v_tabla)
        into v_filas using p_gym;
    exception when insufficient_privilege then
      v_filas := 0;
    end;
    if v_filas > 0 then
      v_partes := v_partes || (v_tabla || '=' || v_filas);
    end if;
  end loop;

  select count(*) into v_filas from public.gyms where id = p_gym;
  if v_filas > 0 then
    v_partes := v_partes || ('gyms=' || v_filas);
  end if;

  select count(*) into v_filas
  from storage.objects
  where bucket_id = 'fotos-perfil'
    and (storage.foldername(name))[1] = p_gym::text;
  if v_filas > 0 then
    v_partes := v_partes || ('fotos=' || v_filas);
  end if;

  select count(*) into v_filas
  from storage.objects
  where bucket_id = 'comprobantes'
    and (storage.foldername(name))[1] = p_gym::text;
  if v_filas > 0 then
    v_partes := v_partes || ('comprobantes=' || v_filas);
  end if;

  return array_to_string(
    array(select p from unnest(v_partes) p order by p collate "C"),
    ', '
  );
end;
$$;

grant execute on function pruebas.filas_visibles(uuid) to authenticated;

set local role authenticated;

-- ---------------------------------------------------------------------------
-- Personas del gym A
-- ---------------------------------------------------------------------------

-- Atleta: solo lo propio (su fila, su ficha, sus contactos...), su gym y las
-- fotos del gym, los tipos de clase y los planes activos. No ve a los demás miembros, ni invitaciones, ni auditoría.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a001","role":"authenticated"}', true);
select is(
  pruebas.filas_visibles('00000000-0000-0000-0000-0000000000a0'),
  'comprobantes=1, consentimientos=2, contactos_emergencia=1, fichas_salud=1, fotos=1, gyms=1, membresias=1, '
  'miembros=1, movimientos=54, pagos=1, planes=1, planes_tipos_clase=1, solicitudes_datos=1, tipos_clase=1',
  'el atleta solo ve lo suyo, los planes activos y el catálogo de movimientos'
);

-- Coach: el gym, todos los miembros y todos los planes. Fichas y contactos solo de sus atletas
-- (ninguno hasta que existan las reservas, F3).
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a002","role":"authenticated"}', true);
select is(
  pruebas.filas_visibles('00000000-0000-0000-0000-0000000000a0'),
  'fotos=1, gyms=1, miembros=4, movimientos=54, planes=2, planes_tipos_clase=1, tipos_clase=1',
  'el coach ve el gym, los miembros, los planes y los movimientos, nada más'
);
select throws_ok(
  $$ select public.miembros_con_correo('00000000-0000-0000-0000-0000000000a0') $$,
  '42501',
  null,
  'el coach no puede pedir la lista con correos'
);

-- Admin: todo su gym menos las fichas, que lee por leer_ficha_salud (queda en
-- auditoría).
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a003","role":"authenticated"}', true);
select is(
  pruebas.filas_visibles('00000000-0000-0000-0000-0000000000a0'),
  'auditoria=5, comprobantes=1, consentimientos=3, contactos_emergencia=2, fotos=1, gyms=1, invitaciones=1, '
  'membresias=1, miembros=4, movimientos=54, pagos=1, planes=2, planes_tipos_clase=1, solicitudes_datos=1, tipos_clase=1',
  'el admin ve todo su gym salvo las fichas de salud'
);

-- Inactivo: aunque fue admin y tiene datos propios, no ve nada.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000a004","role":"authenticated"}', true);
select is(
  pruebas.filas_visibles('00000000-0000-0000-0000-0000000000a0'),
  '',
  'una cuenta inactiva no ve nada, ni lo propio'
);

-- ---------------------------------------------------------------------------
-- Personas del gym B: nada del gym A
-- ---------------------------------------------------------------------------

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000b001","role":"authenticated"}', true);
select is(
  pruebas.filas_visibles('00000000-0000-0000-0000-0000000000a0'),
  '',
  'el atleta de otro gym no ve nada del gym A'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000b002","role":"authenticated"}', true);
select is(
  pruebas.filas_visibles('00000000-0000-0000-0000-0000000000a0'),
  '',
  'el coach de otro gym no ve nada del gym A'
);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000b003","role":"authenticated"}', true);
select is(
  pruebas.filas_visibles('00000000-0000-0000-0000-0000000000a0'),
  '',
  'el admin de otro gym no ve nada del gym A'
);

-- Una persona con sesión pero sin gym tampoco.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000c001","role":"authenticated"}', true);
select is(
  pruebas.filas_visibles('00000000-0000-0000-0000-0000000000a0'),
  '',
  'una sesión sin gym no ve nada'
);

select * from finish();
rollback;
