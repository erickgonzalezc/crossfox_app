-- F2-04: el admin asigna un plan a mano (también personal coach y programas
-- especiales, que son planes como cualquier otro). Criterio del plan: el admin
-- asigna un plan a un atleta en menos de un minuto.
--
-- Reglas de renovación (las decidió el dueño del gym el 2026-12-28):
--   * Se puede pagar o asignar antes de que venza: la nueva membresía empieza
--     el día después de que termina la actual.
--   * Si se paga tarde, depende de gyms.configuracion->>'renovacion':
--       'continua' (por defecto): sigue desde el vencimiento, como una
--         mensualidad fija. Venció el 28 y pagó el 30: empieza el 29.
--       'desde_pago': empieza el día del pago.
--   * El admin puede elegir otra fecha de inicio al asignar o al aprobar.

-- ---------------------------------------------------------------------------
-- La fecha en que empezaría la próxima membresía de un miembro, si se paga
-- (o se asigna) en p_fecha.
-- ---------------------------------------------------------------------------

create function privado.inicio_renovacion(p_gym_id uuid, p_miembro_id uuid, p_fecha date)
returns date
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_ultimo_fin date;
  v_modo text;
begin
  select max(m.fin) into v_ultimo_fin
  from public.membresias m
  where m.gym_id = p_gym_id
    and m.miembro_id = p_miembro_id
    and m.estado = 'vigente';

  -- Primera membresía: empieza el día del pago.
  if v_ultimo_fin is null then
    return p_fecha;
  end if;

  -- Al día o adelantado: sigue sin dejar huecos.
  if v_ultimo_fin >= p_fecha - 1 then
    return v_ultimo_fin + 1;
  end if;

  -- Tarde.
  select coalesce(g.configuracion ->> 'renovacion', 'continua') into v_modo
  from public.gyms g
  where g.id = p_gym_id;

  return case when v_modo = 'desde_pago' then p_fecha else v_ultimo_fin + 1 end;
end;
$$;

revoke all on function privado.inicio_renovacion(uuid, uuid, date) from public, anon, authenticated;

-- La opción solo acepta los dos valores conocidos.
alter table public.gyms add constraint gyms_configuracion_renovacion check (
  not configuracion ? 'renovacion'
  or configuracion ->> 'renovacion' in ('continua', 'desde_pago')
);

-- ---------------------------------------------------------------------------
-- Para la pantalla: la fecha de inicio que propone la app al asignar.
-- ---------------------------------------------------------------------------

create function public.inicio_sugerido(p_miembro_id uuid)
returns date
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_gym uuid;
begin
  select m.gym_id into v_gym from public.miembros m where m.id = p_miembro_id;
  if v_gym is null or not privado.tengo_rol(v_gym, 'admin') then
    raise exception 'Solo el admin del gym' using errcode = '42501';
  end if;
  return privado.inicio_renovacion(v_gym, p_miembro_id, privado.hoy(v_gym));
end;
$$;

revoke all on function public.inicio_sugerido(uuid) from public, anon;
grant execute on function public.inicio_sugerido(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Asignar un plan. Crea la membresía (el trigger copia las condiciones del
-- plan y rechaza uno desactivado) y, si la cuenta estaba pendiente, la activa
-- (F1-12: un plan asignado habilita las reservas).
-- ---------------------------------------------------------------------------

create function public.asignar_plan(p_miembro_id uuid, p_plan_id uuid, p_inicio date default null)
returns uuid
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_miembro public.miembros;
  v_id uuid;
begin
  select * into v_miembro from public.miembros m where m.id = p_miembro_id;
  if not found or not privado.tengo_rol(v_miembro.gym_id, 'admin') then
    raise exception 'Solo el admin del gym' using errcode = '42501';
  end if;
  if v_miembro.estado = 'inactivo' then
    raise exception 'La cuenta está inactiva' using errcode = '22023';
  end if;

  insert into public.membresias (gym_id, miembro_id, plan_id, inicio, asignada_por)
  values (
    v_miembro.gym_id,
    v_miembro.id,
    p_plan_id,
    coalesce(p_inicio, privado.inicio_renovacion(v_miembro.gym_id, v_miembro.id, privado.hoy(v_miembro.gym_id))),
    privado.mi_miembro(v_miembro.gym_id)
  )
  returning id into v_id;

  if v_miembro.estado = 'pendiente' then
    update public.miembros set estado = 'activo' where id = v_miembro.id;
    perform privado.auditar(v_miembro.gym_id, 'activar_cuenta', 'miembros', v_miembro.id,
      jsonb_build_object('estado', 'pendiente'), jsonb_build_object('estado', 'activo'));
  end if;

  return v_id;
end;
$$;

revoke all on function public.asignar_plan(uuid, uuid, date) from public, anon;
grant execute on function public.asignar_plan(uuid, uuid, date) to authenticated;

-- ---------------------------------------------------------------------------
-- Cancelar una membresía (un error al asignar, una baja). No se borra: queda
-- cancelada y en la auditoría.
-- ---------------------------------------------------------------------------

create function public.cancelar_membresia(p_membresia_id uuid)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_gym uuid;
begin
  select m.gym_id into v_gym from public.membresias m where m.id = p_membresia_id;
  if v_gym is null or not privado.tengo_rol(v_gym, 'admin') then
    raise exception 'Solo el admin del gym' using errcode = '42501';
  end if;

  update public.membresias
  set estado = 'cancelada', cancelada_en = now()
  where id = p_membresia_id and estado = 'vigente';
end;
$$;

revoke all on function public.cancelar_membresia(uuid) from public, anon;
grant execute on function public.cancelar_membresia(uuid) to authenticated;
