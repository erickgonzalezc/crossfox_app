-- F0-10: el reloj del sistema (pg_cron) está activo y su tarea de prueba funciona.
begin;
create extension if not exists pgtap with schema extensions;

select plan(9);

select has_extension('pg_cron', 'pg_cron está instalado');
select has_extension('pg_net', 'pg_net está instalado');

select is(
  (select schedule from cron.job where jobname = 'latido-reloj'),
  '0 * * * *',
  'la tarea latido-reloj corre cada hora'
);
select ok(
  (select active from cron.job where jobname = 'latido-reloj'),
  'la tarea latido-reloj está activa'
);

-- Ejecutar la tarea a mano deja su registro.
select lives_ok('select privado.registrar_latido()', 'la tarea corre sin errores');
select is(
  (select count(*)::int from privado.latidos_reloj where ejecutado_en = now()),
  1,
  'la ejecución quedó registrada'
);

-- Lo interno no es accesible desde la app. authenticated puede usar el esquema
-- privado solo para las funciones de apoyo de las políticas (F1-02), no para
-- la tarea ni su tabla.
select ok(
  not has_schema_privilege('anon', 'privado', 'usage'),
  'anon no puede usar el esquema privado'
);
select ok(
  not has_table_privilege('authenticated', 'privado.latidos_reloj', 'select'),
  'authenticated no puede leer los latidos'
);
select ok(
  not has_function_privilege('authenticated', 'privado.registrar_latido()', 'execute'),
  'authenticated no puede ejecutar la tarea'
);

select * from finish();
rollback;
