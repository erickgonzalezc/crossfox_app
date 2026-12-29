-- F2-08: estados de membresía (activa, por vencer, vencida) calculados
-- automáticamente. Criterio del plan: el estado cambia solo al llegar la fecha.
-- No se guarda: estado_membresias() lo calcula con la fecha de hoy del gym.
--
-- F2-12: congelamiento por vacaciones o lesión, con tope de días al año.
-- Criterio del plan: la vigencia se extiende por los días congelados.
--
-- Reglas configurables en gyms.configuracion:
--   aviso_vencimiento_dias (1 a 14, por defecto 3): "por vencer" cuando quedan
--     esos días o menos, contando hoy, y no hay renovación pagada.
--   congelamiento_max_dias (0 a 180, por defecto 30): días que un atleta puede
--     congelar en un año calendario (por la fecha de inicio del congelamiento).

-- Números enteros: regla_gym() los lee con ::int. El case asegura que la
-- conversión solo corre si el texto es un entero.
alter table public.gyms add constraint gyms_configuracion_membresias check (
  (not configuracion ? 'aviso_vencimiento_dias'
   or case
        when configuracion ->> 'aviso_vencimiento_dias' ~ '^[0-9]{1,2}$'
          and jsonb_typeof(configuracion -> 'aviso_vencimiento_dias') = 'number'
        then (configuracion ->> 'aviso_vencimiento_dias')::int between 1 and 14
        else false
      end)
  and
  (not configuracion ? 'congelamiento_max_dias'
   or case
        when configuracion ->> 'congelamiento_max_dias' ~ '^[0-9]{1,3}$'
          and jsonb_typeof(configuracion -> 'congelamiento_max_dias') = 'number'
        then (configuracion ->> 'congelamiento_max_dias')::int between 0 and 180
        else false
      end)
);

create function privado.regla_gym(p_gym_id uuid, p_clave text, p_defecto int)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((g.configuracion ->> p_clave)::int, p_defecto)
  from public.gyms g
  where g.id = p_gym_id;
$$;

revoke all on function privado.regla_gym(uuid, text, int) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- congelamientos
-- ---------------------------------------------------------------------------

create table public.congelamientos (
  id uuid primary key default gen_random_uuid(),
  gym_id uuid not null,
  membresia_id uuid not null,
  miembro_id uuid not null,
  inicio date not null,
  dias int not null check (dias between 1 and 180),
  fin date generated always as (inicio + dias - 1) stored,
  motivo text not null check (motivo in ('vacaciones', 'lesion')),
  nota text not null default '' check (char_length(nota) <= 200),
  creado_por uuid,
  creado_en timestamptz not null default now(),
  anulado_en timestamptz,

  unique (gym_id, id),
  foreign key (gym_id, membresia_id) references public.membresias (gym_id, id) on delete cascade,
  foreign key (gym_id, miembro_id) references public.miembros (gym_id, id) on delete cascade,
  foreign key (gym_id, creado_por) references public.miembros (gym_id, id) on delete set null (creado_por),

  -- Dos congelamientos vigentes del mismo atleta no se cruzan.
  constraint congelamientos_sin_traslape exclude using gist (
    miembro_id extensions.gist_uuid_ops with operator(pg_catalog.=),
    daterange(inicio, inicio + dias - 1, '[]') with operator(pg_catalog.&&)
  ) where (anulado_en is null)
);

create index congelamientos_membresia_idx on public.congelamientos (gym_id, membresia_id);

create function privado.auditar_congelamiento()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform privado.auditar(
    new.gym_id,
    case when tg_op = 'INSERT' then 'congelar_membresia' else 'anular_congelamiento' end,
    'congelamientos',
    new.id,
    case tg_op when 'INSERT' then null else to_jsonb(old) end,
    to_jsonb(new)
  );
  return new;
end;
$$;

revoke all on function privado.auditar_congelamiento() from public, anon, authenticated;

create trigger congelamientos_auditoria
after insert or update on public.congelamientos
for each row execute function privado.auditar_congelamiento();

alter table public.congelamientos enable row level security;

revoke all on public.congelamientos from anon, authenticated;
grant select on public.congelamientos to authenticated;

create policy "atleta ve sus congelamientos"
on public.congelamientos for select to authenticated
using (miembro_id = (select privado.mi_miembro(gym_id)));

create policy "admin ve los congelamientos de su gym"
on public.congelamientos for select to authenticated
using ((select privado.tengo_rol(gym_id, 'admin')));

-- ---------------------------------------------------------------------------
-- Correr un número de días el fin de una membresía y las renovaciones
-- vigentes que la siguen (para que no se crucen). Las más lejanas primero:
-- así la restricción de traslape nunca ve dos que se crucen a medio camino.
-- ---------------------------------------------------------------------------

create function privado.correr_membresias(p_membresia_id uuid, p_dias int)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_m public.membresias;
  v_r record;
begin
  select * into v_m from public.membresias where id = p_membresia_id;

  if p_dias > 0 then
    for v_r in
      select id from public.membresias
      where miembro_id = v_m.miembro_id and estado = 'vigente' and inicio > v_m.fin
      order by inicio desc
    loop
      update public.membresias set inicio = inicio + p_dias, fin = fin + p_dias where id = v_r.id;
    end loop;
    update public.membresias set fin = fin + p_dias where id = v_m.id;
  else
    update public.membresias set fin = fin + p_dias where id = v_m.id;
    for v_r in
      select id from public.membresias
      where miembro_id = v_m.miembro_id and estado = 'vigente' and inicio > v_m.fin
      order by inicio
    loop
      update public.membresias set inicio = inicio + p_dias, fin = fin + p_dias where id = v_r.id;
    end loop;
  end if;
end;
$$;

revoke all on function privado.correr_membresias(uuid, int) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Congelar: solo el admin. El congelamiento cae dentro de la membresía, no se
-- cruza con otro, y no pasa el tope del año. La membresía se extiende esos
-- días (y sus renovaciones se corren).
-- ---------------------------------------------------------------------------

create function public.congelar_membresia(
  p_membresia_id uuid,
  p_inicio date,
  p_dias int,
  p_motivo text,
  p_nota text default ''
)
returns uuid
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_m public.membresias;
  v_tope int;
  v_usados int;
  v_id uuid;
begin
  select * into v_m from public.membresias where id = p_membresia_id for update;
  if not found or not privado.tengo_rol(v_m.gym_id, 'admin') then
    raise exception 'Solo el admin del gym' using errcode = '42501';
  end if;
  if v_m.estado <> 'vigente' then
    raise exception 'La membresía no está vigente' using errcode = '22023';
  end if;
  if p_dias is null or p_dias < 1 then
    raise exception 'Los días deben ser al menos 1' using errcode = '22023';
  end if;
  if p_inicio < v_m.inicio or p_inicio > v_m.fin then
    raise exception 'El congelamiento empieza dentro de la membresía' using errcode = '22023';
  end if;

  v_tope := privado.regla_gym(v_m.gym_id, 'congelamiento_max_dias', 30);
  select coalesce(sum(c.dias), 0) into v_usados
  from public.congelamientos c
  where c.miembro_id = v_m.miembro_id
    and c.anulado_en is null
    and extract(year from c.inicio) = extract(year from p_inicio);
  if v_usados + p_dias > v_tope then
    raise exception 'Pasa el tope de % días al año (ya usó %)', v_tope, v_usados using errcode = '22023';
  end if;

  insert into public.congelamientos (gym_id, membresia_id, miembro_id, inicio, dias, motivo, nota, creado_por)
  values (v_m.gym_id, v_m.id, v_m.miembro_id, p_inicio, p_dias, p_motivo, coalesce(trim(p_nota), ''),
          privado.mi_miembro(v_m.gym_id))
  returning id into v_id;

  perform privado.correr_membresias(v_m.id, p_dias);
  return v_id;
end;
$$;

revoke all on function public.congelar_membresia(uuid, date, int, text, text) from public, anon;
grant execute on function public.congelar_membresia(uuid, date, int, text, text) to authenticated;

-- Anular un congelamiento que todavía no empezó (un error, cambió de planes):
-- la membresía vuelve a su fin y sus renovaciones a sus fechas.
create function public.anular_congelamiento(p_congelamiento_id uuid)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_c public.congelamientos;
begin
  select * into v_c from public.congelamientos where id = p_congelamiento_id for update;
  if not found or not privado.tengo_rol(v_c.gym_id, 'admin') then
    raise exception 'Solo el admin del gym' using errcode = '42501';
  end if;
  if v_c.anulado_en is not null then
    return;
  end if;
  if v_c.inicio <= privado.hoy(v_c.gym_id) then
    raise exception 'Solo se anula un congelamiento que no ha empezado' using errcode = '22023';
  end if;

  update public.congelamientos set anulado_en = now() where id = v_c.id;
  perform privado.correr_membresias(v_c.membresia_id, -v_c.dias);
end;
$$;

revoke all on function public.anular_congelamiento(uuid) from public, anon;
grant execute on function public.anular_congelamiento(uuid) to authenticated;

-- Días que le quedan por congelar a un miembro en el año de p_fecha.
create function public.dias_congelables(p_miembro_id uuid, p_fecha date)
returns int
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
  return greatest(0, privado.regla_gym(v_gym, 'congelamiento_max_dias', 30) - coalesce((
    select sum(c.dias)::int from public.congelamientos c
    where c.miembro_id = p_miembro_id and c.anulado_en is null
      and extract(year from c.inicio) = extract(year from p_fecha)
  ), 0));
end;
$$;

revoke all on function public.dias_congelables(uuid, date) from public, anon;
grant execute on function public.dias_congelables(uuid, date) to authenticated;

-- ---------------------------------------------------------------------------
-- F2-08: el estado de la membresía de cada miembro, hoy.
--   activa | por_vencer | congelada | vencida | sin_plan
-- El atleta pide el suyo; coach y admin, los de todo el gym. No trae precios:
-- el coach solo necesita saber si el atleta está al día.
-- ---------------------------------------------------------------------------

create function public.estado_membresias(p_gym_id uuid)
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
        when r.inicio is null and a.fin - v_hoy + 1 <= v_aviso then 'por_vencer'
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
      select m.id, m.plan_nombre, m.inicio, m.fin, m.clases_restantes
      from public.membresias m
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

revoke all on function public.estado_membresias(uuid) from public, anon;
grant execute on function public.estado_membresias(uuid) to authenticated;
