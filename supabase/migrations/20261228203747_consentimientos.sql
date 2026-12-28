-- F1-08: consentimiento y descargo de responsabilidad, con fecha y versión.
-- Criterio del plan: queda registrado quién aceptó y cuándo.
--
-- - Cada aceptación es una fila con el tipo, la versión del texto y la fecha.
--   Revocar no borra la fila: le pone fecha a revocado_en.
-- - Los textos viven en la app (src/legal/textos.ts). Su versión vigente vive
--   aquí, en privado.version_vigente(): al cambiar un texto, una migración
--   cambia su versión y todos lo vuelven a aceptar.
-- - Sin el permiso de datos de salud, la ficha de salud no se llena ni se edita.
--   Revocarlo borra la ficha (Ley 8968: sin consentimiento no se guardan datos
--   sensibles).

create table public.consentimientos (
  id uuid primary key default gen_random_uuid(),
  gym_id uuid not null,
  miembro_id uuid not null,
  tipo text not null check (tipo in ('descargo', 'datos_salud', 'publicar_resultados', 'terminos')),
  version_documento text not null check (char_length(version_documento) between 1 and 40),
  aceptado_en timestamptz not null default now(),
  revocado_en timestamptz,
  check (revocado_en is null or revocado_en >= aceptado_en),
  foreign key (gym_id, miembro_id) references public.miembros (gym_id, id) on delete cascade
);

-- Una sola aceptación vigente por tipo y versión.
create unique index consentimientos_vigente_idx
  on public.consentimientos (miembro_id, tipo, version_documento)
  where revocado_en is null;
create index consentimientos_gym_idx on public.consentimientos (gym_id);

alter table public.consentimientos enable row level security;
revoke all on public.consentimientos from anon, authenticated;
grant select on public.consentimientos to authenticated;

create policy "cada quien lee sus consentimientos"
on public.consentimientos for select to authenticated
using (miembro_id = (select privado.mi_miembro(gym_id)));

create policy "admin lee los consentimientos de su gym"
on public.consentimientos for select to authenticated
using ((select privado.tengo_rol(gym_id, 'admin')));

-- ---------------------------------------------------------------------------
-- Versiones vigentes de los textos
-- ---------------------------------------------------------------------------

create function privado.version_vigente(p_tipo text)
returns text
language sql
immutable
set search_path = ''
as $$
  select case p_tipo
    when 'descargo' then '2026-12-28'
    when 'datos_salud' then '2026-12-28'
  end;
$$;

revoke all on function privado.version_vigente(text) from public, anon;
grant execute on function privado.version_vigente(text) to authenticated;

-- ¿Este miembro aceptó la versión vigente de este texto y no la revocó?
create function privado.tiene_consentimiento(p_miembro_id uuid, p_tipo text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.consentimientos c
    where c.miembro_id = p_miembro_id
      and c.tipo = p_tipo
      and c.version_documento = privado.version_vigente(p_tipo)
      and c.revocado_en is null
  );
$$;

revoke all on function privado.tiene_consentimiento(uuid, text) from public, anon;
grant execute on function privado.tiene_consentimiento(uuid, text) to authenticated;

-- ---------------------------------------------------------------------------
-- Aceptar y revocar: solo con funciones, que validan y dejan auditoría
-- ---------------------------------------------------------------------------

create function public.aceptar_consentimiento(p_gym_id uuid, p_tipo text, p_version text)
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
  -- Solo la versión vigente: aceptar un texto viejo no sirve de nada.
  if privado.version_vigente(p_tipo) is null or p_version is distinct from privado.version_vigente(p_tipo) then
    raise exception 'Ese texto no está vigente' using errcode = '22023';
  end if;

  insert into public.consentimientos (gym_id, miembro_id, tipo, version_documento)
  values (p_gym_id, v_miembro, p_tipo, p_version)
  on conflict (miembro_id, tipo, version_documento) where revocado_en is null do nothing
  returning id into v_id;

  if v_id is null then -- ya lo había aceptado
    select c.id into v_id from public.consentimientos c
    where c.miembro_id = v_miembro and c.tipo = p_tipo
      and c.version_documento = p_version and c.revocado_en is null;
  else
    perform privado.auditar(p_gym_id, 'aceptar_' || p_tipo, 'consentimientos', v_id, null,
      jsonb_build_object('version', p_version));
  end if;

  return v_id;
end;
$$;

create function public.revocar_consentimiento(p_gym_id uuid, p_tipo text)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_miembro uuid := privado.mi_miembro(p_gym_id);
begin
  if v_miembro is null then
    raise exception 'No eres miembro de este gym' using errcode = '42501';
  end if;
  -- El descargo es requisito para entrenar: no se revoca, se deja el gym.
  if p_tipo not in ('datos_salud', 'publicar_resultados') then
    raise exception 'Este consentimiento no se revoca' using errcode = '22023';
  end if;

  update public.consentimientos
  set revocado_en = now()
  where miembro_id = v_miembro and tipo = p_tipo and revocado_en is null;

  if found then
    perform privado.auditar(p_gym_id, 'revocar_' || p_tipo, 'consentimientos', v_miembro, null, null);
  end if;

  if p_tipo = 'datos_salud' then
    delete from public.fichas_salud where miembro_id = v_miembro;
    if found then
      perform privado.auditar(p_gym_id, 'borrar_ficha_salud', 'fichas_salud', v_miembro, null, null);
    end if;
  end if;
end;
$$;

revoke all on function public.aceptar_consentimiento(uuid, text, text) from public, anon;
revoke all on function public.revocar_consentimiento(uuid, text) from public, anon;
grant execute on function public.aceptar_consentimiento(uuid, text, text) to authenticated;
grant execute on function public.revocar_consentimiento(uuid, text) to authenticated;

-- ---------------------------------------------------------------------------
-- La ficha de salud ahora exige el permiso de datos de salud vigente
-- ---------------------------------------------------------------------------

drop policy "cada quien crea su ficha" on public.fichas_salud;
drop policy "cada quien edita su ficha" on public.fichas_salud;

create policy "cada quien crea su ficha, con permiso"
on public.fichas_salud for insert to authenticated
with check (
  miembro_id = (select privado.mi_miembro(gym_id))
  and (select privado.tiene_consentimiento(miembro_id, 'datos_salud'))
);

create policy "cada quien edita su ficha, con permiso"
on public.fichas_salud for update to authenticated
using (miembro_id = (select privado.mi_miembro(gym_id)))
with check (
  miembro_id = (select privado.mi_miembro(gym_id))
  and (select privado.tiene_consentimiento(miembro_id, 'datos_salud'))
);
