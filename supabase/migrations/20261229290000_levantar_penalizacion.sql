-- F5-04: el admin levanta una penalización. Criterio del plan: la
-- penalización se quita y queda en el historial.
--
-- No se borra: se guarda quién la levantó, cuándo y por qué
-- (levantada_en, levantada_por, motivo_levantamiento), y reservar_clase() deja
-- de rechazar porque solo cuenta las que tienen levantada_en en null. La
-- reserva sigue como no-show: lo que se perdona es el castigo, no la falta.
-- Queda además en la auditoría.

create function public.levantar_penalizacion(p_penalizacion_id uuid, p_motivo text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_pena public.penalizaciones;
  v_motivo text := nullif(btrim(p_motivo), '');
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

  update public.penalizaciones
  set levantada_en = now(),
      levantada_por = privado.mi_miembro(v_pena.gym_id),
      motivo_levantamiento = v_motivo
  where id = p_penalizacion_id;

  perform privado.auditar(v_pena.gym_id, 'levantar_penalizacion', 'penalizaciones', v_pena.id,
    jsonb_build_object('levantada_en', null),
    jsonb_build_object('levantada_en', now(), 'motivo', v_motivo));
end;
$$;

revoke all on function public.levantar_penalizacion(uuid, text) from public, anon;
grant execute on function public.levantar_penalizacion(uuid, text) to authenticated;
