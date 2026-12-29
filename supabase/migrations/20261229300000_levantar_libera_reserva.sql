-- F5-04 y F5-05, decisión del dueño del gym (2026-12-29): levantar una
-- penalización también quita la reserva de la falta. Así:
--   * deja de contar como la clase de ese día (y de la semana), y el atleta
--     puede reservar otra, también el mismo día;
--   * si se descontó una clase del paquete, vuelve.
--
-- La reserva no se borra: pasa a 'cancelada' (cancelada_por = el admin), y la
-- penalización queda levantada en el historial con su motivo. Todo queda en la
-- auditoría.
--
-- Orden: primero se levanta la penalización y después se cancela la reserva.
-- El trigger de F5-03 (no-show → otro estado) solo borra penalizaciones sin
-- levantar, así que la levantada se conserva.

create or replace function public.levantar_penalizacion(p_penalizacion_id uuid, p_motivo text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_pena public.penalizaciones;
  v_reserva public.reservas;
  v_motivo text := nullif(btrim(p_motivo), '');
  v_yo uuid;
begin
  select * into v_pena from public.penalizaciones where id = p_penalizacion_id for update;
  if v_pena.id is null or not privado.tengo_rol(v_pena.gym_id, 'admin') then
    perform privado.rechazar('sin_permiso', 'Solo el admin levanta penalizaciones');
  end if;
  if v_pena.levantada_en is not null then
    perform privado.rechazar('ya_levantada', 'Esta penalización ya se levantó');
  end if;
  if v_motivo is null or char_length(v_motivo) > 300 then
    perform privado.rechazar('motivo_invalido', 'Escribe el motivo (hasta 300 caracteres)');
  end if;
  v_yo := privado.mi_miembro(v_pena.gym_id);

  update public.penalizaciones
  set levantada_en = now(), levantada_por = v_yo, motivo_levantamiento = v_motivo
  where id = p_penalizacion_id;

  perform privado.auditar(v_pena.gym_id, 'levantar_penalizacion', 'penalizaciones', v_pena.id,
    jsonb_build_object('levantada_en', null),
    jsonb_build_object('levantada_en', now(), 'motivo', v_motivo));

  -- La reserva de la falta deja de contar y devuelve su clase.
  select * into v_reserva from public.reservas
  where id = v_pena.reserva_id and estado = 'no_show'
  for update;
  if v_reserva.id is not null then
    update public.reservas
    set estado = 'cancelada', cancelada_en = now(), cancelada_por = v_yo, desconto_clase = false
    where id = v_reserva.id;

    if v_reserva.desconto_clase then
      update public.membresias set clases_restantes = clases_restantes + 1 where id = v_reserva.membresia_id;
    end if;

    perform privado.auditar(v_pena.gym_id, 'quitar_falta', 'reservas', v_reserva.id,
      jsonb_build_object('estado', 'no_show', 'desconto_clase', v_reserva.desconto_clase),
      jsonb_build_object('estado', 'cancelada', 'clase_devuelta', v_reserva.desconto_clase));
  end if;
end;
$$;
