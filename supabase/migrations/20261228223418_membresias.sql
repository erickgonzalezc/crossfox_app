-- F2-03: membresías. Criterio del plan: un atleta tiene como máximo una
-- membresía activa.
--
-- También cubre en la base dos reglas de otros tickets:
--   F2-10: la membresía copia las condiciones del plan al crearse; cambiar el
--          plan después no la altera.
--   F2-02: un plan desactivado no se puede asignar.
--
-- Nadie escribe la tabla directo: la crean y la cambian funciones del admin
-- (F2-04 asignar un plan, F2-07 aprobar un pago). El atleta lee las suyas y el
-- admin las de su gym.

create extension if not exists btree_gist with schema extensions;

create table public.membresias (
  id uuid primary key default gen_random_uuid(),
  gym_id uuid not null,
  miembro_id uuid not null,
  plan_id uuid not null,

  -- Copia congelada del plan (F2-10). La llena el trigger membresias_congelar_plan.
  plan_nombre text not null,
  precio numeric(12, 2) not null check (precio >= 0),
  moneda text not null check (moneda in ('CRC', 'USD')),
  tipo_limite text not null check (tipo_limite in ('ilimitado', 'por_semana', 'paquete')),
  clases_por_semana int,
  clases_paquete int,
  tipos_clase_ids uuid[] not null default '{}', -- vacío = todos los tipos

  inicio date not null,
  fin date not null, -- incluido; se extiende con congelamientos (F2-12)
  clases_restantes int check (clases_restantes >= 0), -- solo paquetes
  estado text not null default 'vigente' check (estado in ('vigente', 'cancelada')),
  cancelada_en timestamptz,
  asignada_por uuid,
  creado_en timestamptz not null default now(),
  actualizado_en timestamptz not null default now(),

  unique (gym_id, id),
  check (fin >= inicio),
  check ((tipo_limite = 'paquete') = (clases_restantes is not null)),
  check ((estado = 'cancelada') = (cancelada_en is not null)),
  foreign key (gym_id, miembro_id) references public.miembros (gym_id, id) on delete cascade,
  foreign key (gym_id, plan_id) references public.planes (gym_id, id) on delete restrict,
  foreign key (gym_id, asignada_por) references public.miembros (gym_id, id) on delete set null (asignada_por),

  -- Una sola membresía vigente a la vez: dos vigentes del mismo atleta no
  -- pueden compartir ni un día. Una renovación puede empezar el día después
  -- de que termina la actual.
  constraint membresias_sin_traslape exclude using gist (
    miembro_id extensions.gist_uuid_ops with operator(pg_catalog.=),
    daterange(inicio, fin, '[]') with operator(pg_catalog.&&)
  ) where (estado = 'vigente')
);

create index membresias_miembro_idx on public.membresias (gym_id, miembro_id, fin desc);

create trigger membresias_actualizado_en
before update on public.membresias
for each row execute function privado.tocar_actualizado_en();

-- ---------------------------------------------------------------------------
-- Al crear una membresía, copia las condiciones del plan, sin importar lo que
-- traiga la fila. El fin, si no viene, sale de la vigencia del plan; las
-- clases del paquete, del plan.
-- ---------------------------------------------------------------------------

create function privado.congelar_plan()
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
  new.fin := coalesce(new.fin, new.inicio + v_plan.vigencia_dias - 1);
  new.clases_restantes := case
    when v_plan.tipo_limite = 'paquete' then coalesce(new.clases_restantes, v_plan.clases_paquete)
  end;
  return new;
end;
$$;

revoke all on function privado.congelar_plan() from public, anon, authenticated;

create trigger membresias_congelar_plan
before insert on public.membresias
for each row execute function privado.congelar_plan();

-- El plan y sus condiciones no se cambian después de crear la membresía.
create function privado.membresia_inmutable()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if (new.gym_id, new.miembro_id, new.plan_id, new.plan_nombre, new.precio, new.moneda,
      new.tipo_limite, new.clases_por_semana, new.clases_paquete, new.tipos_clase_ids)
     is distinct from
     (old.gym_id, old.miembro_id, old.plan_id, old.plan_nombre, old.precio, old.moneda,
      old.tipo_limite, old.clases_por_semana, old.clases_paquete, old.tipos_clase_ids) then
    raise exception 'Las condiciones de una membresía no se cambian' using errcode = '22023';
  end if;
  return new;
end;
$$;

revoke all on function privado.membresia_inmutable() from public, anon, authenticated;

create trigger membresias_inmutable
before update on public.membresias
for each row execute function privado.membresia_inmutable();

-- Cada cambio queda en la auditoría.
create function privado.auditar_membresia()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform privado.auditar(
    new.gym_id,
    case tg_op when 'INSERT' then 'crear_membresia' else 'editar_membresia' end,
    'membresias',
    new.id,
    case tg_op when 'INSERT' then null else to_jsonb(old) end,
    to_jsonb(new)
  );
  return new;
end;
$$;

revoke all on function privado.auditar_membresia() from public, anon, authenticated;

create trigger membresias_auditoria
after insert or update on public.membresias
for each row execute function privado.auditar_membresia();

-- ---------------------------------------------------------------------------
-- Acceso
-- ---------------------------------------------------------------------------

alter table public.membresias enable row level security;

revoke all on public.membresias from anon, authenticated;
grant select on public.membresias to authenticated;

create policy "atleta ve sus membresías"
on public.membresias for select to authenticated
using (miembro_id = (select privado.mi_miembro(gym_id)));

create policy "admin ve las membresías de su gym"
on public.membresias for select to authenticated
using ((select privado.tengo_rol(gym_id, 'admin')));
