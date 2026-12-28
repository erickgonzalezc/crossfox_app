-- F0-10: reloj del sistema.
-- pg_cron corre tareas programadas dentro de la base (no-shows, vencimientos,
-- generación de sesiones). pg_net permite que esas tareas llamen por HTTP a
-- funciones Edge, por ejemplo para enviar correos con Resend (F6-04).
--
-- Importante: pg_cron interpreta los horarios en UTC, no en hora de Costa Rica.
-- Costa Rica es UTC-6 todo el año (sin horario de verano): las 6:00 a. m. en
-- Costa Rica son '0 12 * * *'.

create extension if not exists pg_cron;
create extension if not exists pg_net with schema extensions;

-- Esquema para lo interno: la API de Supabase no lo expone y ningún usuario
-- de la app tiene acceso (docs/reglas-de-acceso.md, "Funciones de apoyo").
create schema if not exists privado;
revoke all on schema privado from public, anon, authenticated;

-- Tarea de prueba: deja una fila por cada ejecución, para comprobar que el
-- reloj funciona y desde cuándo.
create table privado.latidos_reloj (
  id bigint generated always as identity primary key,
  tarea text not null,
  ejecutado_en timestamptz not null default now()
);
alter table privado.latidos_reloj enable row level security;

create function privado.registrar_latido()
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into privado.latidos_reloj (tarea) values ('latido-reloj');

  -- Limpieza para no gastar espacio: se guardan solo los últimos 7 días,
  -- tanto de los latidos como del historial de ejecuciones de pg_cron,
  -- que si no se limpia crece sin límite.
  delete from privado.latidos_reloj where ejecutado_en < now() - interval '7 days';
  delete from cron.job_run_details where end_time < now() - interval '7 days';
end;
$$;

revoke all on function privado.registrar_latido() from public, anon, authenticated;

-- Cada hora en punto. Con nombre, para que volver a correr esto actualice la
-- tarea en vez de duplicarla.
select cron.schedule('latido-reloj', '0 * * * *', 'select privado.registrar_latido()');
