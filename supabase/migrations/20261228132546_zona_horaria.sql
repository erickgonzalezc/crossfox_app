-- F0-04: primera migración.
-- Todo el sistema opera en hora de Costa Rica (ver plan, "Zona horaria").
-- Las fechas se guardan como timestamptz; esto solo define la zona por defecto
-- de las sesiones de base de datos, por ejemplo para now()::date y pg_cron.
alter database postgres set timezone to 'America/Costa_Rica';
