-- F1-17: exportar y eliminar datos personales a solicitud del atleta.
-- Criterio del plan: el atleta descarga sus datos y puede pedir su eliminación.
--
-- - Exportar es inmediato: exportar_mis_datos() devuelve todo lo del atleta en
--   ese gym y deja la solicitud registrada como resuelta.
-- - Eliminar es una solicitud que resuelve el admin (Ley 8968: el responsable
--   responde). Al aprobarla se borran los datos personales y la cuenta queda
--   inactiva. Se conservan los registros que hay que guardar: la constancia
--   de los consentimientos, la auditoría y, en la fase 2, los pagos.

create table public.solicitudes_datos (
  id uuid primary key default gen_random_uuid(),
  gym_id uuid not null,
  miembro_id uuid not null,
  tipo text not null check (tipo in ('exportar', 'eliminar')),
  estado text not null default 'pendiente' check (estado in ('pendiente', 'resuelta', 'rechazada')),
  motivo_rechazo text check (char_length(motivo_rechazo) <= 300),
  creada_en timestamptz not null default now(),
  resuelta_en timestamptz,
  resuelta_por uuid,
  foreign key (gym_id, miembro_id) references public.miembros (gym_id, id) on delete cascade,
  foreign key (gym_id, resuelta_por) references public.miembros (gym_id, id) on delete set null (resuelta_por)
);

-- Una sola solicitud de eliminación pendiente por miembro.
create unique index solicitudes_datos_eliminar_pendiente_idx
  on public.solicitudes_datos (miembro_id)
  where tipo = 'eliminar' and estado = 'pendiente';
create index solicitudes_datos_gym_idx on public.solicitudes_datos (gym_id, estado, creada_en);

alter table public.solicitudes_datos enable row level security;
revoke all on public.solicitudes_datos from anon, authenticated;
grant select on public.solicitudes_datos to authenticated;

create policy "cada quien lee sus solicitudes"
on public.solicitudes_datos for select to authenticated
using (miembro_id = (select privado.mi_miembro(gym_id)));

create policy "admin lee las solicitudes de su gym"
on public.solicitudes_datos for select to authenticated
using ((select privado.tengo_rol(gym_id, 'admin')));

-- ---------------------------------------------------------------------------
-- Exportar
-- ---------------------------------------------------------------------------

create function public.exportar_mis_datos(p_gym_id uuid)
returns jsonb
language plpgsql
volatile -- registra la solicitud
security definer
set search_path = ''
as $$
declare
  v_miembro uuid := privado.mi_miembro(p_gym_id);
  v_datos jsonb;
begin
  if v_miembro is null then
    raise exception 'No eres miembro de este gym' using errcode = '42501';
  end if;

  select jsonb_build_object(
    'generado_en', now(),
    'gym', jsonb_build_object('nombre', g.nombre, 'slug', g.slug),
    'cuenta', jsonb_build_object('correo', u.email, 'creada_en', u.created_at),
    'perfil', jsonb_build_object(
      'nombre', m.nombre,
      'apellidos', m.apellidos,
      'telefono', m.telefono,
      'fecha_nacimiento', m.fecha_nacimiento,
      'foto', m.foto_path,
      'roles', m.roles,
      'estado', m.estado,
      'miembro_desde', m.creado_en,
      'perfil_completo_en', m.perfil_completo_en
    ),
    'ficha_salud', (
      select jsonb_build_object(
        'condiciones', f.condiciones, 'lesiones', f.lesiones, 'alergias', f.alergias,
        'medicamentos', f.medicamentos, 'alerta_coach', f.alerta_coach, 'actualizada_en', f.actualizado_en)
      from public.fichas_salud f where f.miembro_id = m.id
    ),
    'contactos_emergencia', coalesce((
      select jsonb_agg(jsonb_build_object('nombre', c.nombre, 'parentesco', c.parentesco, 'telefono', c.telefono)
        order by c.creado_en)
      from public.contactos_emergencia c where c.miembro_id = m.id
    ), '[]'::jsonb),
    'consentimientos', coalesce((
      select jsonb_agg(jsonb_build_object('tipo', c.tipo, 'version', c.version_documento,
        'aceptado_en', c.aceptado_en, 'revocado_en', c.revocado_en) order by c.aceptado_en)
      from public.consentimientos c where c.miembro_id = m.id
    ), '[]'::jsonb),
    'solicitudes_datos', coalesce((
      select jsonb_agg(jsonb_build_object('tipo', s.tipo, 'estado', s.estado,
        'creada_en', s.creada_en, 'resuelta_en', s.resuelta_en) order by s.creada_en)
      from public.solicitudes_datos s where s.miembro_id = m.id
    ), '[]'::jsonb)
  )
  into v_datos
  from public.miembros m
  join public.gyms g on g.id = m.gym_id
  join auth.users u on u.id = m.usuario_id
  where m.id = v_miembro;

  insert into public.solicitudes_datos (gym_id, miembro_id, tipo, estado, resuelta_en)
  values (p_gym_id, v_miembro, 'exportar', 'resuelta', now());

  return v_datos;
end;
$$;

-- ---------------------------------------------------------------------------
-- Pedir y resolver la eliminación
-- ---------------------------------------------------------------------------

create function public.pedir_eliminacion(p_gym_id uuid)
returns uuid
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_miembro uuid := privado.mi_miembro(p_gym_id);
  v_id uuid;
begin
  if v_miembro is null then
    raise exception 'No eres miembro de este gym' using errcode = '42501';
  end if;

  insert into public.solicitudes_datos (gym_id, miembro_id, tipo)
  values (p_gym_id, v_miembro, 'eliminar')
  on conflict (miembro_id) where tipo = 'eliminar' and estado = 'pendiente' do nothing
  returning id into v_id;

  if v_id is null then -- ya había una pendiente
    select s.id into v_id from public.solicitudes_datos s
    where s.miembro_id = v_miembro and s.tipo = 'eliminar' and s.estado = 'pendiente';
  else
    perform privado.auditar(p_gym_id, 'pedir_eliminacion', 'solicitudes_datos', v_id, null, null);
  end if;
  return v_id;
end;
$$;

-- El admin aprueba (borra los datos personales) o rechaza con un motivo.
-- La foto la borra la app antes, con la API de Storage (Postgres no puede).
create function public.resolver_eliminacion(p_solicitud_id uuid, p_aprobar boolean, p_motivo text default null)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_sol public.solicitudes_datos;
begin
  select * into v_sol from public.solicitudes_datos s where s.id = p_solicitud_id for update;
  if v_sol.id is null or not privado.tengo_rol(v_sol.gym_id, 'admin') then
    raise exception 'Solo el admin del gym' using errcode = '42501';
  end if;
  if v_sol.tipo <> 'eliminar' or v_sol.estado <> 'pendiente' then
    raise exception 'La solicitud ya se resolvió' using errcode = '22023';
  end if;

  if not p_aprobar then
    if char_length(trim(coalesce(p_motivo, ''))) < 3 then
      raise exception 'Rechazar necesita un motivo' using errcode = '22023';
    end if;
    update public.solicitudes_datos
    set estado = 'rechazada', motivo_rechazo = trim(p_motivo), resuelta_en = now(),
        resuelta_por = privado.mi_miembro(v_sol.gym_id)
    where id = v_sol.id;
    perform privado.auditar(v_sol.gym_id, 'rechazar_eliminacion', 'solicitudes_datos', v_sol.id, null,
      jsonb_build_object('motivo', trim(p_motivo)));
    return;
  end if;

  -- El gym nunca se queda sin admin activo.
  if exists (
    select 1 from public.miembros m
    where m.id = v_sol.miembro_id and 'admin' = any (m.roles) and m.estado = 'activo'
  ) and not exists (
    select 1 from public.miembros m
    where m.gym_id = v_sol.gym_id and m.id <> v_sol.miembro_id and m.estado = 'activo' and 'admin' = any (m.roles)
  ) then
    raise exception 'El gym necesita al menos un admin activo' using errcode = '23514';
  end if;

  delete from public.fichas_salud where miembro_id = v_sol.miembro_id;
  delete from public.contactos_emergencia where miembro_id = v_sol.miembro_id;
  update public.consentimientos
  set revocado_en = now()
  where miembro_id = v_sol.miembro_id and tipo in ('datos_salud', 'publicar_resultados') and revocado_en is null;
  update public.miembros
  set nombre = '', apellidos = '', telefono = null, fecha_nacimiento = null, foto_path = null,
      perfil_completo_en = null, estado = 'inactivo'
  where id = v_sol.miembro_id;

  update public.solicitudes_datos
  set estado = 'resuelta', resuelta_en = now(), resuelta_por = privado.mi_miembro(v_sol.gym_id)
  where id = v_sol.id;

  perform privado.auditar(v_sol.gym_id, 'eliminar_datos', 'miembros', v_sol.miembro_id, null, null);
end;
$$;

revoke all on function public.exportar_mis_datos(uuid) from public, anon;
revoke all on function public.pedir_eliminacion(uuid) from public, anon;
revoke all on function public.resolver_eliminacion(uuid, boolean, text) from public, anon;
grant execute on function public.exportar_mis_datos(uuid) to authenticated;
grant execute on function public.pedir_eliminacion(uuid) to authenticated;
grant execute on function public.resolver_eliminacion(uuid, boolean, text) to authenticated;
