-- F0-12: pruebas base del sistema. Deben pasar siempre, con cualquier migración.
-- Cada archivo corre en una transacción que se deshace al final: no deja datos.
begin;
create extension if not exists pgtap with schema extensions;

select plan(3);

-- Zona horaria (migración 20261228132546_zona_horaria).
select is(
  current_setting('TimeZone'),
  'America/Costa_Rica',
  'la base opera en hora de Costa Rica'
);

-- Principio 1 de docs/reglas-de-acceso.md: todo cerrado por defecto.
select is_empty(
  $$
    select c.relname
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public'
      and c.relkind in ('r', 'p')
      and not c.relrowsecurity
  $$,
  'todas las tablas de public tienen RLS activado'
);

-- Ninguna política abre datos a visitantes sin sesión. Una política sin
-- "to authenticated" queda para el rol public, que incluye a anon.
select is_empty(
  $$
    select tablename || '.' || policyname
    from pg_policies
    where schemaname = 'public'
      and roles && array['anon', 'public']::name[]
  $$,
  'ninguna política de public aplica a anon'
);

select * from finish();
rollback;
