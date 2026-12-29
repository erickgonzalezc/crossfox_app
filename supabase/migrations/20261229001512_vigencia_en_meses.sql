-- La vigencia de un plan se define en meses (pedido del dueño del gym,
-- 2026-12-29). Los días quedan como segunda opción para la clase suelta y el
-- pase de visitante (F2-13).
--
-- Regla del fin de una membresía en meses: cada membresía tiene un día de
-- corte, y vence ese día del mes que toca. Si empieza el 29 de diciembre, el
-- corte es el 28: vence el 28 de enero; la renovación empieza el 29 y vence el
-- 28 de febrero; la siguiente empieza el 1 de marzo y vence el 28 de marzo.
-- La renovación hereda el corte, así no se corre en febrero. Si empieza el
-- día 1, el corte es el último día del mes. En un mes sin ese día (30 en
-- febrero), vence el último día del mes.

alter table public.planes
  add column vigencia int,
  add column vigencia_unidad text not null default 'meses' check (vigencia_unidad in ('meses', 'dias'));

-- Los planes que ya existen: múltiplos de 30 días pasan a meses.
update public.planes
set vigencia = case when vigencia_dias % 30 = 0 then vigencia_dias / 30 else vigencia_dias end,
    vigencia_unidad = case when vigencia_dias % 30 = 0 then 'meses' else 'dias' end;

alter table public.planes
  alter column vigencia set not null,
  drop column vigencia_dias,
  add constraint planes_vigencia_valida check (
    case vigencia_unidad
      when 'meses' then vigencia between 1 and 24
      when 'dias' then vigencia between 1 and 400
    end
  );

grant insert (vigencia, vigencia_unidad) on public.planes to authenticated;
grant update (vigencia, vigencia_unidad) on public.planes to authenticated;

-- El día de corte de cada membresía en meses (1 a 31; 31 = último día del
-- mes). Null en las de días.
alter table public.membresias
  add column dia_corte smallint check (dia_corte between 1 and 31);

-- ---------------------------------------------------------------------------
-- El día de corte para una membresía que empieza en p_inicio: el de la
-- membresía vigente que termina justo el día antes (una renovación sin
-- huecos), o el día anterior al inicio.
-- ---------------------------------------------------------------------------

create function privado.dia_corte(p_gym_id uuid, p_miembro_id uuid, p_inicio date)
returns smallint
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (
      select m.dia_corte
      from public.membresias m
      where m.gym_id = p_gym_id
        and m.miembro_id = p_miembro_id
        and m.estado = 'vigente'
        and m.fin = p_inicio - 1
        and m.dia_corte is not null
      limit 1
    ),
    case when extract(day from p_inicio) = 1 then 31 else extract(day from p_inicio)::smallint - 1 end
  )::smallint;
$$;

revoke all on function privado.dia_corte(uuid, uuid, date) from public, anon, authenticated;

-- El último día (incluido) de una membresía que empieza en p_inicio.
create function privado.fin_membresia(p_inicio date, p_vigencia int, p_unidad text, p_dia_corte int)
returns date
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_mes date;    -- primer día del mes en que vence
  v_ultimo date; -- último día de ese mes
begin
  if p_unidad = 'dias' then
    return p_inicio + p_vigencia - 1;
  end if;
  -- Se cuenta desde el día antes del inicio: 29 de diciembre + 1 mes → enero.
  v_mes := (date_trunc('month', p_inicio - 1) + make_interval(months => p_vigencia))::date;
  v_ultimo := (v_mes + interval '1 month')::date - 1;
  return least(v_mes + p_dia_corte - 1, v_ultimo);
end;
$$;

revoke all on function privado.fin_membresia(date, int, text, int) from public, anon, authenticated;

-- El trigger que congela el plan en la membresía (F2-03) calcula el corte y
-- el fin con la regla nueva.
create or replace function privado.congelar_plan()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_plan public.planes;
begin
  select * into v_plan
  from public.planes p
  where p.gym_id = new.gym_id and p.id = new.plan_id;

  if not found then
    raise exception 'El plan no existe en este gym' using errcode = '23503';
  end if;
  if not v_plan.activo then
    raise exception 'El plan está desactivado' using errcode = '22023';
  end if;

  new.plan_nombre := v_plan.nombre;
  new.precio := v_plan.precio;
  new.moneda := v_plan.moneda;
  new.tipo_limite := v_plan.tipo_limite;
  new.clases_por_semana := v_plan.clases_por_semana;
  new.clases_paquete := v_plan.clases_paquete;
  new.tipos_clase_ids := array(
    select ptc.tipo_clase_id
    from public.planes_tipos_clase ptc
    where ptc.plan_id = v_plan.id
    order by ptc.tipo_clase_id
  );
  new.dia_corte := case
    when v_plan.vigencia_unidad = 'meses' then privado.dia_corte(new.gym_id, new.miembro_id, new.inicio)
  end;
  new.fin := coalesce(
    new.fin,
    privado.fin_membresia(new.inicio, v_plan.vigencia, v_plan.vigencia_unidad, new.dia_corte)
  );
  new.clases_restantes := case
    when v_plan.tipo_limite = 'paquete' then coalesce(new.clases_restantes, v_plan.clases_paquete)
  end;
  return new;
end;
$$;

-- El corte tampoco se cambia después.
create or replace function privado.membresia_inmutable()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if (new.gym_id, new.miembro_id, new.plan_id, new.plan_nombre, new.precio, new.moneda,
      new.tipo_limite, new.clases_por_semana, new.clases_paquete, new.tipos_clase_ids, new.dia_corte)
     is distinct from
     (old.gym_id, old.miembro_id, old.plan_id, old.plan_nombre, old.precio, old.moneda,
      old.tipo_limite, old.clases_por_semana, old.clases_paquete, old.tipos_clase_ids, old.dia_corte) then
    raise exception 'Las condiciones de una membresía no se cambian' using errcode = '22023';
  end if;
  return new;
end;
$$;

-- ---------------------------------------------------------------------------
-- Para la pantalla: hasta cuándo duraría la membresía antes de asignarla.
-- ---------------------------------------------------------------------------

create function public.fin_sugerido(p_miembro_id uuid, p_plan_id uuid, p_inicio date)
returns date
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_gym uuid;
  v_plan public.planes;
begin
  select m.gym_id into v_gym from public.miembros m where m.id = p_miembro_id;
  if v_gym is null or not privado.tengo_rol(v_gym, 'admin') then
    raise exception 'Solo el admin del gym' using errcode = '42501';
  end if;
  select * into v_plan from public.planes p where p.gym_id = v_gym and p.id = p_plan_id;
  if not found then
    raise exception 'El plan no existe en este gym' using errcode = '23503';
  end if;
  return privado.fin_membresia(
    p_inicio,
    v_plan.vigencia,
    v_plan.vigencia_unidad,
    privado.dia_corte(v_gym, p_miembro_id, p_inicio)
  );
end;
$$;

revoke all on function public.fin_sugerido(uuid, uuid, date) from public, anon;
grant execute on function public.fin_sugerido(uuid, uuid, date) to authenticated;
