-- F3-05: cancelar_reserva(). Criterio del plan: cancelar a tiempo devuelve la
-- clase; después del corte se rechaza.
--
-- Reglas:
--   * Cancela el atleta dueño de la reserva, o un coach o el admin del gym a su
--     nombre (queda en la auditoría). Las reglas son las mismas para todos.
--   * Una reserva se cancela hasta el corte (15 minutos antes, configurable
--     con corte_reserva_min). Después se rechaza: no llegar es un no-show
--     (fase 5), y el admin lo puede levantar.
--   * Un lugar en la lista de espera se suelta hasta que empiece la clase.
--   * Si al reservar se descontó una clase del paquete, vuelve al paquete.
--   * Cancelar dos veces no falla: la segunda no hace nada.
--   * Una reserva con asistencia o no-show ya no se cancela.
-- Los errores de regla responden con P0001 y el código en el hint: cerrada,
-- no_cancelable.

create function public.cancelar_reserva(p_reserva_id uuid)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_sesion_id uuid;
  v_sesion public.sesiones;
  v_reserva public.reservas;
  v_yo uuid;
  v_corte int;
begin
  select r.sesion_id into v_sesion_id from public.reservas r where r.id = p_reserva_id;
  if not found then
    raise exception 'La reserva no existe' using errcode = '42501';
  end if;

  -- El mismo orden de bloqueo que reservar_clase (primero la sesión), para
  -- que una reserva y una cancelación a la vez no se traben.
  select * into v_sesion from public.sesiones s where s.id = v_sesion_id for update;
  select * into v_reserva from public.reservas r where r.id = p_reserva_id for update;

  v_yo := privado.mi_miembro(v_reserva.gym_id);
  if v_yo is null
     or (v_reserva.miembro_id <> v_yo and not privado.soy_staff(v_reserva.gym_id)) then
    raise exception 'No puedes cancelar esta reserva' using errcode = '42501';
  end if;

  if v_reserva.estado = 'cancelada' then
    return;
  end if;
  if v_reserva.estado not in ('reservada', 'en_espera') then
    perform privado.rechazar('no_cancelable', 'Esta reserva ya no se puede cancelar');
  end if;

  if now() >= v_sesion.inicia_en then
    perform privado.rechazar('cerrada', 'La clase ya empezó');
  end if;
  v_corte := privado.regla_gym(v_reserva.gym_id, 'corte_reserva_min', 15);
  if v_reserva.estado = 'reservada' and now() > v_sesion.inicia_en - make_interval(mins => v_corte) then
    perform privado.rechazar('cerrada',
      format('Ya no se puede cancelar: faltan menos de %s minutos para la clase', v_corte));
  end if;

  update public.reservas
  set estado = 'cancelada', cancelada_en = now(), cancelada_por = v_yo, desconto_clase = false
  where id = v_reserva.id;

  if v_reserva.desconto_clase then
    update public.membresias set clases_restantes = clases_restantes + 1 where id = v_reserva.membresia_id;
  end if;

  if v_reserva.miembro_id <> v_yo then
    perform privado.auditar(v_reserva.gym_id, 'cancelar_a_nombre', 'reservas', v_reserva.id,
      jsonb_build_object('estado', v_reserva.estado), jsonb_build_object('estado', 'cancelada'));
  end if;

  -- Fase 5: aquí se promueve al primero de la lista de espera.
end;
$$;

revoke all on function public.cancelar_reserva(uuid) from public, anon;
grant execute on function public.cancelar_reserva(uuid) to authenticated;
