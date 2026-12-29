-- F2-07: el admin aprueba o rechaza con motivo los pagos pendientes.
-- Criterio del plan: al aprobar se activa o extiende la membresía.
-- F2-11: dos clics en aprobar no extienden la membresía dos veces.
--
-- La clave de idempotencia es el propio pago: aprobar_pago() bloquea su fila
-- (for update) y, si ya estaba aprobado, devuelve la misma membresía sin crear
-- otra. Dos aprobaciones al mismo tiempo esperan una a la otra. Por eso no
-- hace falta la columna clave_idempotencia del modelo de datos.

-- ---------------------------------------------------------------------------
-- Aprobar: crea la membresía con las reglas de renovación según el día del
-- pago (o la fecha que elija el admin) y activa una cuenta pendiente.
-- ---------------------------------------------------------------------------

create function public.aprobar_pago(p_pago_id uuid, p_inicio date default null)
returns uuid
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_pago public.pagos;
  v_membresia uuid;
begin
  select * into v_pago from public.pagos p where p.id = p_pago_id for update;
  if not found or not privado.tengo_rol(v_pago.gym_id, 'admin') then
    raise exception 'Solo el admin del gym' using errcode = '42501';
  end if;

  -- Ya aprobado (un segundo clic, otra pestaña): la misma membresía.
  if v_pago.estado = 'aprobado' then
    return v_pago.membresia_id;
  end if;
  if v_pago.estado = 'rechazado' then
    raise exception 'El pago ya fue rechazado' using errcode = '22023';
  end if;

  -- asignar_plan revisa la cuenta, el plan activo y el traslape, copia el
  -- plan y activa una cuenta pendiente.
  v_membresia := public.asignar_plan(
    v_pago.miembro_id,
    v_pago.plan_id,
    coalesce(p_inicio, privado.inicio_renovacion(v_pago.gym_id, v_pago.miembro_id, v_pago.fecha_pago))
  );

  update public.pagos
  set estado = 'aprobado',
      membresia_id = v_membresia,
      revisado_por = privado.mi_miembro(v_pago.gym_id),
      revisado_en = now()
  where id = v_pago.id;

  return v_membresia;
end;
$$;

revoke all on function public.aprobar_pago(uuid, date) from public, anon;
grant execute on function public.aprobar_pago(uuid, date) to authenticated;

-- ---------------------------------------------------------------------------
-- Rechazar: con un motivo que el atleta ve en su historial. Después puede
-- reportar otro pago.
-- ---------------------------------------------------------------------------

create function public.rechazar_pago(p_pago_id uuid, p_motivo text)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_pago public.pagos;
begin
  select * into v_pago from public.pagos p where p.id = p_pago_id for update;
  if not found or not privado.tengo_rol(v_pago.gym_id, 'admin') then
    raise exception 'Solo el admin del gym' using errcode = '42501';
  end if;
  if v_pago.estado <> 'pendiente' then
    raise exception 'El pago ya fue revisado' using errcode = '22023';
  end if;
  if char_length(trim(coalesce(p_motivo, ''))) not between 3 and 300 then
    raise exception 'Falta el motivo' using errcode = '22023';
  end if;

  update public.pagos
  set estado = 'rechazado',
      motivo_rechazo = trim(p_motivo),
      revisado_por = privado.mi_miembro(v_pago.gym_id),
      revisado_en = now()
  where id = v_pago.id;
end;
$$;

revoke all on function public.rechazar_pago(uuid, text) from public, anon;
grant execute on function public.rechazar_pago(uuid, text) to authenticated;
