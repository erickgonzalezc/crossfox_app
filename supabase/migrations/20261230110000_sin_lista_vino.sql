-- F5-12: si nadie pasa lista, nadie queda penalizado (decisión del dueño del
-- gym, 2026-12-30). No pasar lista es un olvido del coach, no del atleta.
--
-- Cambia el no-show automático de F5-02. Cuando ya pasó el plazo del gym
-- (gyms.configuracion.no_show_auto_horas, por defecto 2 horas desde el inicio),
-- cada clase con reservas sin marcar se cierra así:
--
--   * Nadie del staff marcó a nadie en la clase: todas las reservas sin marcar
--     pasan a 'asistio'. Sin penalización.
--   * El staff marcó a alguien (asistió o no vino): empezó a pasar lista, y
--     los que dejó sin marcar pasan a 'no_show', como antes, con su
--     penalización (trigger de F5-03).
--
-- "Marcado por el staff" = asistio o no_show con asistencia_marcada_por puesto
-- (marcar_asistencia() lo pone siempre). Lo que marca esta tarea deja
-- asistencia_marcada_por en null, así se distingue y el staff lo corrige con
-- marcar_asistencia() dentro de los 2 días, como antes.
--
-- En los dos casos la clase del paquete queda usada, igual que hasta ahora.

create or replace function privado.marcar_no_shows()
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_marcadas int;
begin
  with vencidas as (
    select r.id,
           exists (
             select 1 from public.reservas o
             where o.sesion_id = r.sesion_id
               and o.estado in ('asistio', 'no_show')
               and o.asistencia_marcada_por is not null
           ) as hubo_lista
    from public.reservas r
    join public.sesiones s on s.id = r.sesion_id
    where r.estado = 'reservada'
      and s.estado <> 'cancelada'
      and s.inicia_en > now() - interval '2 days'
      and now() >= s.inicia_en + make_interval(hours => privado.regla_gym(s.gym_id, 'no_show_auto_horas', 2))
  )
  update public.reservas r
  set estado = case when v.hubo_lista then 'no_show' else 'asistio' end
  from vencidas v
  where v.id = r.id;
  get diagnostics v_marcadas = row_count;
  return v_marcadas;
end;
$$;

revoke all on function privado.marcar_no_shows() from public, anon, authenticated;
