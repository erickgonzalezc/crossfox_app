-- F2-05: el atleta reporta su pago (monto, fecha, método y foto del
-- comprobante). Criterio del plan: el pago queda en estado pendiente.
-- F2-15: los comprobantes viven en un bucket privado, con tipo y tamaño
-- validados; se ven con URLs firmadas que vencen. Criterio: un comprobante no
-- es accesible por URL pública.
--
-- También el pago en efectivo (decisión del dueño del gym, 2026-12-28): el
-- admin lo registra, queda aprobado y renueva la membresía en el mismo paso.
-- Aprobar o rechazar un pago reportado llega en F2-07.

-- ---------------------------------------------------------------------------
-- Comprobantes: {gym_id}/{miembro_id}/{archivo}. 2 MB como tope; la app los
-- comprime antes de subirlos (F2-06).
-- ---------------------------------------------------------------------------

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('comprobantes', 'comprobantes', false, 2097152, array['image/jpeg', 'image/png', 'image/webp']);

-- Ver: el dueño del comprobante y el admin de su gym.
create policy "cada quien ve sus comprobantes"
on storage.objects for select to authenticated
using (
  bucket_id = 'comprobantes'
  and (storage.foldername(name))[2]
    = privado.mi_miembro(privado.uuid_o_nulo((storage.foldername(name))[1]))::text
);

create policy "admin ve los comprobantes de su gym"
on storage.objects for select to authenticated
using (
  bucket_id = 'comprobantes'
  and privado.tengo_rol(privado.uuid_o_nulo((storage.foldername(name))[1]), 'admin')
);

-- Subir: solo a mi carpeta. No hay políticas de cambiar ni borrar: un
-- comprobante enviado queda como prueba del pago.
create policy "cada quien sube sus comprobantes"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'comprobantes'
  and (storage.foldername(name))[2]
    = privado.mi_miembro(privado.uuid_o_nulo((storage.foldername(name))[1]))::text
);

-- ---------------------------------------------------------------------------
-- pagos
-- ---------------------------------------------------------------------------

create table public.pagos (
  id uuid primary key default gen_random_uuid(),
  gym_id uuid not null,
  miembro_id uuid not null,
  plan_id uuid not null,
  membresia_id uuid, -- la que creó al aprobarse
  monto numeric(12, 2) not null check (monto > 0),
  moneda text not null check (moneda in ('CRC', 'USD')),
  fecha_pago date not null,
  metodo text not null check (metodo in ('sinpe', 'transferencia', 'tarjeta', 'efectivo')),
  comprobante_path text check (char_length(comprobante_path) <= 300),
  estado text not null default 'pendiente' check (estado in ('pendiente', 'aprobado', 'rechazado')),
  motivo_rechazo text check (char_length(motivo_rechazo) <= 300),
  registrado_por uuid, -- quién lo creó: el atleta, o el admin si fue en efectivo
  revisado_por uuid,
  revisado_en timestamptz,
  creado_en timestamptz not null default now(),
  actualizado_en timestamptz not null default now(),

  unique (gym_id, id),
  -- Un reporte del atleta siempre trae comprobante; el efectivo no.
  check (metodo = 'efectivo' or comprobante_path is not null),
  -- El comprobante está en la carpeta del atleta.
  check (comprobante_path is null or comprobante_path like gym_id::text || '/' || miembro_id::text || '/%'),
  check ((estado = 'aprobado') = (membresia_id is not null)),
  check ((estado = 'pendiente') = (revisado_en is null)),
  check (estado <> 'rechazado' or char_length(trim(motivo_rechazo)) > 0),

  foreign key (gym_id, miembro_id) references public.miembros (gym_id, id) on delete cascade,
  foreign key (gym_id, plan_id) references public.planes (gym_id, id) on delete restrict,
  foreign key (gym_id, membresia_id) references public.membresias (gym_id, id) on delete restrict,
  foreign key (gym_id, registrado_por) references public.miembros (gym_id, id) on delete set null (registrado_por),
  foreign key (gym_id, revisado_por) references public.miembros (gym_id, id) on delete set null (revisado_por)
);

-- Un solo pago en revisión por atleta: si se equivocó, espera la respuesta.
create unique index pagos_un_pendiente on public.pagos (miembro_id) where estado = 'pendiente';
create index pagos_gym_estado_idx on public.pagos (gym_id, estado, creado_en desc);
create index pagos_miembro_idx on public.pagos (gym_id, miembro_id, creado_en desc);

create trigger pagos_actualizado_en
before update on public.pagos
for each row execute function privado.tocar_actualizado_en();

create function privado.auditar_pago()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform privado.auditar(
    new.gym_id,
    case
      when tg_op = 'INSERT' and new.estado = 'aprobado' then 'registrar_pago_efectivo'
      when tg_op = 'INSERT' then 'reportar_pago'
      when new.estado = 'aprobado' then 'aprobar_pago'
      when new.estado = 'rechazado' then 'rechazar_pago'
      else 'editar_pago'
    end,
    'pagos',
    new.id,
    case tg_op when 'INSERT' then null else to_jsonb(old) end,
    to_jsonb(new)
  );
  return new;
end;
$$;

revoke all on function privado.auditar_pago() from public, anon, authenticated;

create trigger pagos_auditoria
after insert or update on public.pagos
for each row execute function privado.auditar_pago();

alter table public.pagos enable row level security;

revoke all on public.pagos from anon, authenticated;
grant select on public.pagos to authenticated;

create policy "atleta ve sus pagos"
on public.pagos for select to authenticated
using (miembro_id = (select privado.mi_miembro(gym_id)));

create policy "admin ve los pagos de su gym"
on public.pagos for select to authenticated
using ((select privado.tengo_rol(gym_id, 'admin')));

-- ---------------------------------------------------------------------------
-- El periodo que cubriría un pago hecho en p_fecha, para mostrarlo antes de
-- reportar o registrar. Lo pide el atleta para sí mismo, o el admin para
-- cualquiera de su gym.
-- ---------------------------------------------------------------------------

create function privado.periodo_de_pago(p_gym_id uuid, p_miembro_id uuid, p_plan_id uuid, p_fecha date)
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
  v_inicio := privado.inicio_renovacion(p_gym_id, p_miembro_id, p_fecha);
  return query select v_inicio, privado.fin_membresia(
    v_inicio, v_plan.vigencia, v_plan.vigencia_unidad, privado.dia_corte(p_gym_id, p_miembro_id, v_inicio));
end;
$$;

revoke all on function privado.periodo_de_pago(uuid, uuid, uuid, date) from public, anon, authenticated;

create function public.periodo_de_pago(p_miembro_id uuid, p_plan_id uuid, p_fecha date)
returns table (inicio date, fin date)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_gym uuid;
begin
  select m.gym_id into v_gym from public.miembros m where m.id = p_miembro_id;
  -- coalesce: si no soy miembro, mi_miembro es null y la comparación también.
  if v_gym is null
     or not (coalesce(privado.mi_miembro(v_gym) = p_miembro_id, false) or privado.tengo_rol(v_gym, 'admin')) then
    raise exception 'Sin acceso' using errcode = '42501';
  end if;
  return query select * from privado.periodo_de_pago(v_gym, p_miembro_id, p_plan_id, p_fecha);
end;
$$;

revoke all on function public.periodo_de_pago(uuid, uuid, date) from public, anon;
grant execute on function public.periodo_de_pago(uuid, uuid, date) to authenticated;

-- ---------------------------------------------------------------------------
-- El atleta reporta su pago. Queda pendiente hasta que el admin lo revise.
-- ---------------------------------------------------------------------------

create function public.reportar_pago(
  p_gym_id uuid,
  p_plan_id uuid,
  p_monto numeric,
  p_fecha_pago date,
  p_metodo text,
  p_comprobante_path text
)
returns uuid
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_miembro uuid := privado.mi_miembro(p_gym_id);
  v_hoy date := privado.hoy(p_gym_id);
  v_plan public.planes;
  v_id uuid;
begin
  if v_miembro is null then
    raise exception 'No eres miembro de este gym' using errcode = '42501';
  end if;
  if p_metodo not in ('sinpe', 'transferencia', 'tarjeta') then
    raise exception 'El efectivo lo registra el admin' using errcode = '22023';
  end if;
  if p_fecha_pago > v_hoy or p_fecha_pago < v_hoy - 60 then
    raise exception 'La fecha del pago no es válida' using errcode = '22023';
  end if;

  select * into v_plan from public.planes p where p.gym_id = p_gym_id and p.id = p_plan_id;
  if not found or not v_plan.activo then
    raise exception 'El plan no está disponible' using errcode = '22023';
  end if;

  -- El comprobante tiene que estar subido, en mi carpeta.
  if p_comprobante_path is null
     or p_comprobante_path not like p_gym_id::text || '/' || v_miembro::text || '/%'
     or not exists (
       select 1 from storage.objects o
       where o.bucket_id = 'comprobantes' and o.name = p_comprobante_path
     ) then
    raise exception 'Falta el comprobante' using errcode = '22023';
  end if;

  insert into public.pagos (
    gym_id, miembro_id, plan_id, monto, moneda, fecha_pago, metodo, comprobante_path, registrado_por
  )
  values (
    p_gym_id, v_miembro, p_plan_id, p_monto, v_plan.moneda, p_fecha_pago, p_metodo, p_comprobante_path, v_miembro
  )
  returning id into v_id;

  return v_id;
end;
$$;

revoke all on function public.reportar_pago(uuid, uuid, numeric, date, text, text) from public, anon;
grant execute on function public.reportar_pago(uuid, uuid, numeric, date, text, text) to authenticated;

-- ---------------------------------------------------------------------------
-- El admin registra un pago en efectivo: queda aprobado y crea la membresía
-- en el mismo paso, con la fecha de inicio de las reglas de renovación según
-- el día del pago (o la que elija el admin).
-- ---------------------------------------------------------------------------

create function public.registrar_pago_efectivo(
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
    coalesce(p_inicio, privado.inicio_renovacion(v_miembro.gym_id, p_miembro_id, p_fecha_pago))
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

revoke all on function public.registrar_pago_efectivo(uuid, uuid, numeric, date, date) from public, anon;
grant execute on function public.registrar_pago_efectivo(uuid, uuid, numeric, date, date) to authenticated;

-- ---------------------------------------------------------------------------
-- La exportación de datos (F1-17) incluye membresías y pagos.
-- ---------------------------------------------------------------------------

alter function public.exportar_mis_datos(uuid) rename to exportar_datos_base;
alter function public.exportar_datos_base(uuid) set schema privado;
revoke all on function privado.exportar_datos_base(uuid) from public, anon, authenticated;

create function public.exportar_mis_datos(p_gym_id uuid)
returns jsonb
language plpgsql
volatile -- registra la solicitud
security definer
set search_path = ''
as $$
declare
  v_datos jsonb := privado.exportar_datos_base(p_gym_id); -- revisa que sea miembro
  v_miembro uuid := privado.mi_miembro(p_gym_id);
begin
  return v_datos || jsonb_build_object(
    'membresias', coalesce((
      select jsonb_agg(jsonb_build_object('plan', m.plan_nombre, 'precio', m.precio, 'moneda', m.moneda,
        'inicio', m.inicio, 'fin', m.fin, 'estado', m.estado) order by m.inicio)
      from public.membresias m where m.miembro_id = v_miembro
    ), '[]'::jsonb),
    'pagos', coalesce((
      select jsonb_agg(jsonb_build_object('monto', p.monto, 'moneda', p.moneda, 'fecha_pago', p.fecha_pago,
        'metodo', p.metodo, 'estado', p.estado, 'motivo_rechazo', p.motivo_rechazo) order by p.fecha_pago)
      from public.pagos p where p.miembro_id = v_miembro
    ), '[]'::jsonb)
  );
end;
$$;

revoke all on function public.exportar_mis_datos(uuid) from public, anon;
grant execute on function public.exportar_mis_datos(uuid) to authenticated;
