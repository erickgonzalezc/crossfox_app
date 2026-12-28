-- F1-07: contactos de emergencia (mínimo uno obligatorio).
-- Criterio del plan: no se completa el perfil sin al menos un contacto.
--
-- - El atleta crea, edita y borra sus contactos (hasta 3). El admin los lee;
--   el coach, los de sus atletas (privado.es_mi_atleta, fase 3).
-- - completar_perfil() marca miembros.perfil_completo_en solo si están todos
--   los requisitos, y devuelve los que faltan. F1-14 lo usa en la bienvenida.
-- - Si después falta un requisito (borra su último contacto, retira el
--   permiso de datos de salud), el perfil vuelve a quedar incompleto.

create table public.contactos_emergencia (
  id uuid primary key default gen_random_uuid(),
  gym_id uuid not null,
  miembro_id uuid not null,
  nombre text not null check (char_length(trim(nombre)) between 2 and 80),
  parentesco text not null default '' check (char_length(parentesco) <= 40),
  telefono text not null check (telefono ~ '^\+?[0-9 ()-]{6,30}$'),
  creado_en timestamptz not null default now(),
  actualizado_en timestamptz not null default now(),
  foreign key (gym_id, miembro_id) references public.miembros (gym_id, id) on delete cascade
);

create index contactos_emergencia_miembro_idx on public.contactos_emergencia (miembro_id);
create index contactos_emergencia_gym_idx on public.contactos_emergencia (gym_id);

create trigger contactos_emergencia_actualizado_en
before update on public.contactos_emergencia
for each row execute function privado.tocar_actualizado_en();

-- Hasta 3 contactos por miembro.
create function privado.limitar_contactos()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if (select count(*) from public.contactos_emergencia c where c.miembro_id = new.miembro_id) >= 3 then
    raise exception 'Máximo 3 contactos de emergencia' using errcode = '23514';
  end if;
  return new;
end;
$$;

revoke all on function privado.limitar_contactos() from public, anon, authenticated;

create trigger contactos_emergencia_limite
before insert on public.contactos_emergencia
for each row execute function privado.limitar_contactos();

-- Sin contactos, el perfil deja de estar completo.
create function privado.revisar_ultimo_contacto()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not exists (select 1 from public.contactos_emergencia c where c.miembro_id = old.miembro_id) then
    update public.miembros set perfil_completo_en = null where id = old.miembro_id;
  end if;
  return old;
end;
$$;

revoke all on function privado.revisar_ultimo_contacto() from public, anon, authenticated;

create trigger contactos_emergencia_ultimo
after delete on public.contactos_emergencia
for each row execute function privado.revisar_ultimo_contacto();

alter table public.contactos_emergencia enable row level security;
revoke all on public.contactos_emergencia from anon, authenticated;
grant select, insert, delete on public.contactos_emergencia to authenticated;
grant update (nombre, parentesco, telefono) on public.contactos_emergencia to authenticated;

create policy "cada quien lee sus contactos"
on public.contactos_emergencia for select to authenticated
using (miembro_id = (select privado.mi_miembro(gym_id)));

create policy "admin lee los contactos de su gym"
on public.contactos_emergencia for select to authenticated
using ((select privado.tengo_rol(gym_id, 'admin')));

create policy "coach lee los contactos de sus atletas"
on public.contactos_emergencia for select to authenticated
using (privado.tengo_rol(gym_id, 'coach') and privado.es_mi_atleta(gym_id, miembro_id));

create policy "cada quien agrega sus contactos"
on public.contactos_emergencia for insert to authenticated
with check (miembro_id = (select privado.mi_miembro(gym_id)));

create policy "cada quien edita sus contactos"
on public.contactos_emergencia for update to authenticated
using (miembro_id = (select privado.mi_miembro(gym_id)))
with check (miembro_id = (select privado.mi_miembro(gym_id)));

create policy "cada quien borra sus contactos"
on public.contactos_emergencia for delete to authenticated
using (miembro_id = (select privado.mi_miembro(gym_id)));

-- ---------------------------------------------------------------------------
-- Perfil completo
-- ---------------------------------------------------------------------------

-- Lo que le falta a un miembro para tener el perfil completo. Vacío = nada.
create function privado.faltantes_perfil(p_miembro_id uuid)
returns text[]
language sql
stable
security definer
set search_path = ''
as $$
  select array_remove(array[
    case when trim(m.nombre) = '' then 'nombre' end,
    case when not exists (select 1 from public.contactos_emergencia c where c.miembro_id = m.id)
      then 'contacto_emergencia' end,
    case when not privado.tiene_consentimiento(m.id, 'descargo') then 'descargo' end,
    case when not exists (select 1 from public.fichas_salud f where f.miembro_id = m.id)
      then 'ficha_salud' end
  ], null)
  from public.miembros m
  where m.id = p_miembro_id;
$$;

revoke all on function privado.faltantes_perfil(uuid) from public, anon, authenticated;

-- Marca mi perfil como completo si no falta nada, y devuelve lo que falta.
create function public.completar_perfil(p_gym_id uuid)
returns text[]
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_miembro uuid := privado.mi_miembro(p_gym_id);
  v_faltan text[];
begin
  if v_miembro is null then
    raise exception 'No eres miembro de este gym' using errcode = '42501';
  end if;

  v_faltan := privado.faltantes_perfil(v_miembro);
  update public.miembros
  set perfil_completo_en = case
    when cardinality(v_faltan) > 0 then null
    else coalesce(perfil_completo_en, now())
  end
  where id = v_miembro;

  return v_faltan;
end;
$$;

revoke all on function public.completar_perfil(uuid) from public, anon;
grant execute on function public.completar_perfil(uuid) to authenticated;

-- Retirar el permiso de datos de salud borra la ficha (F1-08): ahora además
-- deja el perfil incompleto.
create or replace function public.revocar_consentimiento(p_gym_id uuid, p_tipo text)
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
    update public.miembros set perfil_completo_en = null where id = v_miembro;
  end if;
end;
$$;
