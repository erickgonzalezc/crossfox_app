-- F2-13: pases de visitante (drop-in) y clase suelta.
-- Criterio del plan: un visitante paga y reserva una sola clase.
--
-- Un pase es un plan como cualquier otro (paquete de N clases con vigencia en
-- días), marcado con planes.es_pase. El visitante entra con el código del gym
-- como todos (perfil, ficha de salud y consentimientos), paga y el admin lo
-- aprueba. La reserva llega en la fase 3 y descuenta la clase del paquete.
--
-- Lo que cambia es la fecha de inicio:
--   * Un pase empieza el día del pago (o el día después de la membresía que
--     tenga vigente, para no traslaparse). Nunca "sigue desde el vencimiento".
--   * Una mensualidad pagada tarde con la regla 'continua' sigue desde el
--     vencimiento de la última mensualidad, no del último pase. Si el atleta
--     solo ha tenido pases, empieza el día del pago, como una primera vez.
--   * Un pase no se avisa "por vencer": dura un día o pocos.

alter table public.planes
  add column es_pase boolean not null default false,
  add constraint planes_pase_es_paquete_en_dias check (
    not es_pase or (tipo_limite = 'paquete' and vigencia_unidad = 'dias')
  );

-- Se elige al crear el plan y no cambia después (sin permiso de update): así
-- las membresías ya asignadas no cambian de significado.
grant insert (es_pase) on public.planes to authenticated;

-- ---------------------------------------------------------------------------
-- La fecha de inicio, ahora según el plan. p_plan_id null se trata como una
-- mensualidad (lo usan las llamadas que no saben el plan).
-- ---------------------------------------------------------------------------

drop function privado.inicio_renovacion(uuid, uuid, date);

create function privado.inicio_renovacion(p_gym_id uuid, p_miembro_id uuid, p_fecha date, p_plan_id uuid default null)
returns date
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_pase boolean;
  v_ultimo_fin date;
  v_ultima_mensualidad date;
  v_modo text;
begin
  select coalesce(
    (select p.es_pase from public.planes p where p.gym_id = p_gym_id and p.id = p_plan_id),
    false
  ) into v_pase;

  select
    max(m.fin),
    max(m.fin) filter (where not coalesce(p.es_pase, false))
  into v_ultimo_fin, v_ultima_mensualidad
  from public.membresias m
  left join public.planes p on p.gym_id = m.gym_id and p.id = m.plan_id
  where m.gym_id = p_gym_id
    and m.miembro_id = p_miembro_id
    and m.estado = 'vigente';

  -- Un pase: el día del pago, o después de lo que ya tenga vigente.
  if v_pase then
    return case when v_ultimo_fin >= p_fecha then v_ultimo_fin + 1 else p_fecha end;
  end if;

  -- Primera membresía: empieza el día del pago.
  if v_ultimo_fin is null then
    return p_fecha;
  end if;

  -- Al día o adelantado: sigue sin dejar huecos.
  if v_ultimo_fin >= p_fecha - 1 then
    return v_ultimo_fin + 1;
  end if;

  -- Tarde. Si solo ha tenido pases, es como la primera vez.
  if v_ultima_mensualidad is null then
    return p_fecha;
  end if;

  select coalesce(g.configuracion ->> 'renovacion', 'continua') into v_modo
  from public.gyms g
  where g.id = p_gym_id;

  -- Con 'continua', desde la última mensualidad, pero sin traslaparse con un
  -- pase posterior.
  return case
    when v_modo = 'desde_pago' then p_fecha
    else greatest(v_ultima_mensualidad + 1, v_ultimo_fin + 1)
  end;
end;
$$;

revoke all on function privado.inicio_renovacion(uuid, uuid, date, uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Las funciones que calculan el inicio ahora le pasan el plan.
-- ---------------------------------------------------------------------------

drop function public.inicio_sugerido(uuid);

create function public.inicio_sugerido(p_miembro_id uuid, p_plan_id uuid default null)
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
  return privado.inicio_renovacion(v_gym, p_miembro_id, privado.hoy(v_gym), p_plan_id);
end;
$$;

revoke all on function public.inicio_sugerido(uuid, uuid) from public, anon;
grant execute on function public.inicio_sugerido(uuid, uuid) to authenticated;

create or replace function public.asignar_plan(p_miembro_id uuid, p_plan_id uuid, p_inicio date default null)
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
    coalesce(p_inicio, privado.inicio_renovacion(
      v_miembro.gym_id, v_miembro.id, privado.hoy(v_miembro.gym_id), p_plan_id)),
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

create or replace function privado.periodo_de_pago(p_gym_id uuid, p_miembro_id uuid, p_plan_id uuid, p_fecha date)
returns table (inicio date, fin date)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_plan public.planes;
  v_inicio date;
begin
  select * into v_plan from public.planes p where p.gym_id = p_gym_id and p.id = p_plan_id;
  if not found then
    raise exception 'El plan no existe en este gym' using errcode = '23503';
  end if;
  v_inicio := privado.inicio_renovacion(p_gym_id, p_miembro_id, p_fecha, p_plan_id);
  return query select v_inicio, privado.fin_membresia(
    v_inicio, v_plan.vigencia, v_plan.vigencia_unidad, privado.dia_corte(p_gym_id, p_miembro_id, v_inicio));
end;
$$;

create or replace function public.registrar_pago_efectivo(
  p_miembro_id uuid,
  p_plan_id uuid,
  p_monto numeric,
  p_fecha_pago date,
  p_inicio date default null
)
returns uuid
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_miembro public.miembros;
  v_plan public.planes;
  v_admin uuid;
  v_membresia uuid;
  v_id uuid;
begin
  select * into v_miembro from public.miembros m where m.id = p_miembro_id;
  if not found or not privado.tengo_rol(v_miembro.gym_id, 'admin') then
    raise exception 'Solo el admin del gym' using errcode = '42501';
  end if;
  if p_fecha_pago > privado.hoy(v_miembro.gym_id) then
    raise exception 'La fecha del pago no puede ser futura' using errcode = '22023';
  end if;
  select * into v_plan from public.planes p where p.gym_id = v_miembro.gym_id and p.id = p_plan_id;
  if not found then
    raise exception 'El plan no existe en este gym' using errcode = '23503';
  end if;

  v_admin := privado.mi_miembro(v_miembro.gym_id);

  -- asignar_plan revisa la cuenta, el plan activo y el traslape, y activa una
  -- cuenta pendiente.
  v_membresia := public.asignar_plan(
    p_miembro_id,
    p_plan_id,
    coalesce(p_inicio, privado.inicio_renovacion(v_miembro.gym_id, p_miembro_id, p_fecha_pago, p_plan_id))
  );

  insert into public.pagos (
    gym_id, miembro_id, plan_id, membresia_id, monto, moneda, fecha_pago, metodo,
    estado, registrado_por, revisado_por, revisado_en
  )
  values (
    v_miembro.gym_id, p_miembro_id, p_plan_id, v_membresia, p_monto, v_plan.moneda, p_fecha_pago, 'efectivo',
    'aprobado', v_admin, v_admin, now()
  )
  returning id into v_id;

  return v_id;
end;
$$;

create or replace function public.aprobar_pago(p_pago_id uuid, p_inicio date default null)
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
    coalesce(p_inicio, privado.inicio_renovacion(
      v_pago.gym_id, v_pago.miembro_id, v_pago.fecha_pago, v_pago.plan_id))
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

-- ---------------------------------------------------------------------------
-- Estado (F2-08): un pase no se avisa "por vencer".
-- ---------------------------------------------------------------------------

create or replace function public.estado_membresias(p_gym_id uuid)
returns table (
  miembro_id uuid,
  estado text,
  membresia_id uuid,
  plan_nombre text,
  inicio date,
  fin date,
  dias_restantes int,
  clases_restantes int,
  renovacion_inicio date,
  congelada_hasta date,
  vencio_el date
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_hoy date := privado.hoy(p_gym_id);
  v_aviso int := privado.regla_gym(p_gym_id, 'aviso_vencimiento_dias', 3);
  v_staff boolean := privado.soy_staff(p_gym_id);
  v_yo uuid := privado.mi_miembro(p_gym_id);
begin
  if not v_staff and v_yo is null then
    raise exception 'No eres miembro de este gym' using errcode = '42501';
  end if;

  return query
    select
      mi.id,
      case
        when a.id is null then case when u.fin is null then 'sin_plan' else 'vencida' end
        when c.fin is not null then 'congelada'
        when not a.es_pase and r.inicio is null and a.fin - v_hoy + 1 <= v_aviso then 'por_vencer'
        else 'activa'
      end,
      a.id,
      a.plan_nombre,
      a.inicio,
      a.fin,
      case when a.id is not null then a.fin - v_hoy + 1 end,
      a.clases_restantes,
      r.inicio,
      c.fin,
      case when a.id is null then u.fin end
    from public.miembros mi
    left join lateral (
      select m.id, m.plan_nombre, m.inicio, m.fin, m.clases_restantes, coalesce(p.es_pase, false) as es_pase
      from public.membresias m
      left join public.planes p on p.gym_id = m.gym_id and p.id = m.plan_id
      where m.miembro_id = mi.id and m.estado = 'vigente' and m.inicio <= v_hoy and m.fin >= v_hoy
      limit 1
    ) a on true
    left join lateral (
      select m.inicio from public.membresias m
      where m.miembro_id = mi.id and m.estado = 'vigente' and m.inicio > v_hoy
      order by m.inicio limit 1
    ) r on true
    left join lateral (
      select m.fin from public.membresias m
      where m.miembro_id = mi.id and m.estado = 'vigente' and m.fin < v_hoy
      order by m.fin desc limit 1
    ) u on true
    left join lateral (
      select k.inicio + k.dias - 1 as fin from public.congelamientos k
      where k.membresia_id = a.id and k.anulado_en is null
        and k.inicio <= v_hoy and k.inicio + k.dias - 1 >= v_hoy
      limit 1
    ) c on true
    where mi.gym_id = p_gym_id
      and (v_staff or mi.id = v_yo);
end;
$$;
