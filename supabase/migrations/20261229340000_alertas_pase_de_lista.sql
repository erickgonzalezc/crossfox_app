-- F5-11: alertas de lesión y condición relevante en el pase de lista. Criterio
-- del plan: el coach ve la alerta sin abrir la ficha completa.
--
-- alertas_sesion(sesion) devuelve, por cada atleta inscrito en la clase (no
-- cancelado), la alerta que él mismo escribió para el coach
-- (fichas_salud.alerta_coach, hasta 140 caracteres), y si su ficha tiene
-- lesiones o condiciones anotadas, sin mostrarlas. Solo atletas con algo que
-- avisar.
--
-- Quién: el staff del gym, y solo de los atletas que la regla de F3-09 le deja
-- ver (privado.es_mi_atleta: reserva desde ayer hasta 7 días adelante). No
-- queda en la auditoría como leer_ficha_salud(): la alerta la escribió el
-- atleta para el coach, y el pase de lista la pide cada vez que se abre. Abrir
-- la ficha completa sigue siendo leer_ficha_salud(), que sí se audita.

create function public.alertas_sesion(p_sesion_id uuid)
returns table (miembro_id uuid, alerta text, tiene_lesiones boolean, tiene_condiciones boolean)
language sql
stable
security definer
set search_path = ''
as $$
  select r.miembro_id, nullif(btrim(f.alerta_coach), ''), btrim(f.lesiones) <> '', btrim(f.condiciones) <> ''
  from public.sesiones s
  join public.reservas r on r.sesion_id = s.id and r.estado <> 'cancelada'
  join public.fichas_salud f on f.miembro_id = r.miembro_id
  where s.id = p_sesion_id
    and privado.soy_staff(s.gym_id)
    and privado.es_mi_atleta(s.gym_id, r.miembro_id)
    and (btrim(f.alerta_coach) <> '' or btrim(f.lesiones) <> '' or btrim(f.condiciones) <> '');
$$;

revoke all on function public.alertas_sesion(uuid) from public, anon;
grant execute on function public.alertas_sesion(uuid) to authenticated;
