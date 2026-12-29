-- F3-09: vista del coach. Criterio del plan: el coach ve quién está inscrito.
--
-- Decisión del dueño del gym (2026-12-29): cualquier coach ve todas las clases
-- del gym y quién va a cada una, tengan o no coach asignado (los coaches se
-- cubren entre sí). Las reservas y los nombres ya los lee el staff del gym
-- (políticas de reservas y miembros); aquí se cambia "sus atletas", que decide
-- quién ve los datos sensibles: la ficha de salud y los contactos de
-- emergencia.
--
-- Un atleta es "de los coaches" si tiene una reserva (reservada, en espera,
-- con asistencia o no-show) en cualquier clase del gym desde ayer hasta 7 días
-- adelante. Así el coach ve la salud de quien viene a entrenar, no la de todo
-- el gym. Quien llama ya tiene que ser coach (leer_ficha_salud y la política
-- de contactos lo revisan).

create or replace function privado.es_mi_atleta(p_gym_id uuid, p_miembro_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select privado.soy_staff(p_gym_id)
     and exists (
       select 1 from public.reservas r
       where r.gym_id = p_gym_id
         and r.miembro_id = p_miembro_id
         and r.estado <> 'cancelada'
         and r.fecha_local between privado.hoy(p_gym_id) - 1 and privado.hoy(p_gym_id) + 7
     );
$$;
