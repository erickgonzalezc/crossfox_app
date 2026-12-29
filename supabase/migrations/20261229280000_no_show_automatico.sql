-- F5-02: no-show automático. Criterio del plan: las reservas sin asistencia
-- pasan a no-show solas.
--
-- Si nadie pasó lista, una tarea de pg_cron marca como no-show las reservas
-- que siguen en 'reservada' cuando ya pasó el tiempo configurado desde el
-- inicio de la clase. El tiempo lo define cada gym en
-- gyms.configuracion.no_show_auto_horas (1 a 24, por defecto 2).
--
-- El no-show automático deja asistencia_marcada_por en null (así se distingue
-- del que marcó el staff), y la penalización la pone el mismo trigger de
-- F5-03. El staff lo puede corregir con marcar_asistencia() dentro de los 2
-- días, y la corrección queda en la auditoría.
--
-- Solo mira clases de los últimos 2 días (la misma ventana del pase de lista),
-- para no tocar reservas viejas al instalar esto.

alter table public.gyms add constraint gyms_configuracion_no_show check (
  not configuracion ? 'no_show_auto_horas'
  or case
       when configuracion ->> 'no_show_auto_horas' ~ '^[0-9]{1,2}$'
         and jsonb_typeof(configuracion -> 'no_show_auto_horas') = 'number'
       then (configuracion ->> 'no_show_auto_horas')::int between 1 and 24
       else false
     end
);

create function privado.marcar_no_shows()
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_marcadas int;
begin
  update public.reservas r
  set estado = 'no_show'
  from public.sesiones s
  where s.id = r.sesion_id
    and r.estado = 'reservada'
    and s.estado <> 'cancelada'
    and s.inicia_en > now() - interval '2 days'
    and now() >= s.inicia_en + make_interval(hours => privado.regla_gym(s.gym_id, 'no_show_auto_horas', 2));
  get diagnostics v_marcadas = row_count;
  return v_marcadas;
end;
$$;

revoke all on function privado.marcar_no_shows() from public, anon, authenticated;

-- Cada 15 minutos: el no-show llega a lo sumo 15 minutos después del plazo.
select cron.schedule('marcar-no-shows', '*/15 * * * *', 'select privado.marcar_no_shows()');
