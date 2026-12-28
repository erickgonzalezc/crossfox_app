-- F1-06: ficha de salud del atleta (docs/modelo-de-datos.md, docs/reglas-de-acceso.md).
-- Criterio del plan: solo el atleta, su coach y el admin pueden leerla.
--
-- - El atleta lee, crea y edita su propia ficha directo en la tabla.
-- - El admin y el coach no leen la tabla: usan leer_ficha_salud(), que deja
--   cada lectura en la auditoría (Postgres no tiene triggers de lectura).
-- - "Su coach" son los coaches de las clases del atleta. Las clases y las
--   reservas llegan en la fase 3; hasta entonces la función solo deja leer
--   al admin, y privado.es_mi_atleta() responde que no.

-- ---------------------------------------------------------------------------
-- auditoria: solo se inserta. F1-16 agrega los demás triggers y la pantalla.
-- ---------------------------------------------------------------------------

create table public.auditoria (
  id bigint generated always as identity primary key,
  gym_id uuid not null references public.gyms (id) on delete restrict,
  actor_id uuid, -- miembro que hizo la acción; null si fue el sistema
  accion text not null check (char_length(accion) between 3 and 60),
  tabla text,
  registro_id uuid,
  antes jsonb,
  despues jsonb,
  creado_en timestamptz not null default now(),
  -- Si se borra el miembro (F1-17), la fila queda y solo se pierde quién fue.
  foreign key (gym_id, actor_id) references public.miembros (gym_id, id) on delete set null (actor_id)
);

create index auditoria_gym_creado_idx on public.auditoria (gym_id, creado_en desc);
create index auditoria_registro_idx on public.auditoria (registro_id);

alter table public.auditoria enable row level security;
revoke all on public.auditoria from anon, authenticated;
grant select on public.auditoria to authenticated;

create policy "admin lee la auditoría de su gym"
on public.auditoria for select to authenticated
using ((select privado.tengo_rol(gym_id, 'admin')));

-- Escribe una fila de auditoría. Solo la llaman triggers y funciones security
-- definer: nadie tiene permiso de insert sobre la tabla.
create function privado.auditar(
  p_gym_id uuid,
  p_accion text,
  p_tabla text,
  p_registro_id uuid,
  p_antes jsonb,
  p_despues jsonb
)
returns void
language sql
volatile
security definer
set search_path = ''
as $$
  insert into public.auditoria (gym_id, actor_id, accion, tabla, registro_id, antes, despues)
  values (p_gym_id, privado.mi_miembro(p_gym_id), p_accion, p_tabla, p_registro_id, p_antes, p_despues);
$$;

revoke all on function privado.auditar(uuid, text, text, uuid, jsonb, jsonb) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- fichas_salud: una por miembro. Textos libres y cortos; ninguno obligatorio
-- ("ninguna" también es una respuesta válida).
-- ---------------------------------------------------------------------------

create table public.fichas_salud (
  miembro_id uuid primary key,
  gym_id uuid not null,
  condiciones text not null default '' check (char_length(condiciones) <= 1000),
  lesiones text not null default '' check (char_length(lesiones) <= 1000),
  alergias text not null default '' check (char_length(alergias) <= 1000),
  medicamentos text not null default '' check (char_length(medicamentos) <= 1000),
  -- Lo que el coach debe saber en clase; le llega en el pase de lista (F5-11)
  -- sin abrir la ficha completa.
  alerta_coach text not null default '' check (char_length(alerta_coach) <= 140),
  creado_en timestamptz not null default now(),
  actualizado_en timestamptz not null default now(),
  foreign key (gym_id, miembro_id) references public.miembros (gym_id, id) on delete cascade
);

create index fichas_salud_gym_idx on public.fichas_salud (gym_id);

create trigger fichas_salud_actualizado_en
before update on public.fichas_salud
for each row execute function privado.tocar_actualizado_en();

alter table public.fichas_salud enable row level security;
revoke all on public.fichas_salud from anon, authenticated;
grant select, insert on public.fichas_salud to authenticated;
grant update (condiciones, lesiones, alergias, medicamentos, alerta_coach) on public.fichas_salud to authenticated;

-- mi_miembro() solo devuelve miembros pendientes o activos: un inactivo no ve
-- ni edita su ficha.
create policy "cada quien lee su ficha"
on public.fichas_salud for select to authenticated
using (miembro_id = (select privado.mi_miembro(gym_id)));

create policy "cada quien crea su ficha"
on public.fichas_salud for insert to authenticated
with check (miembro_id = (select privado.mi_miembro(gym_id)));

create policy "cada quien edita su ficha"
on public.fichas_salud for update to authenticated
using (miembro_id = (select privado.mi_miembro(gym_id)))
with check (miembro_id = (select privado.mi_miembro(gym_id)));

-- Cada cambio queda en la auditoría, con el antes y el después.
create function privado.auditar_ficha_salud()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform privado.auditar(
    new.gym_id,
    case tg_op when 'INSERT' then 'crear_ficha_salud' else 'editar_ficha_salud' end,
    'fichas_salud',
    new.miembro_id,
    case tg_op when 'INSERT' then null else to_jsonb(old) end,
    to_jsonb(new)
  );
  return new;
end;
$$;

revoke all on function privado.auditar_ficha_salud() from public, anon, authenticated;

create trigger fichas_salud_auditoria
after insert or update on public.fichas_salud
for each row execute function privado.auditar_ficha_salud();

-- ---------------------------------------------------------------------------
-- Lectura por el admin y el coach
-- ---------------------------------------------------------------------------

-- ¿Es este miembro atleta de alguna clase que doy, de ayer a 7 días adelante?
-- Sin clases ni reservas todavía (fase 3), la respuesta es no.
create function privado.es_mi_atleta(p_gym_id uuid, p_miembro_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select false;
$$;

revoke all on function privado.es_mi_atleta(uuid, uuid) from public, anon;
grant execute on function privado.es_mi_atleta(uuid, uuid) to authenticated;

create function public.leer_ficha_salud(p_miembro_id uuid)
returns table (
  condiciones text,
  lesiones text,
  alergias text,
  medicamentos text,
  alerta_coach text,
  actualizado_en timestamptz
)
language plpgsql
volatile -- escribe en la auditoría
security definer
set search_path = ''
as $$
declare
  v_gym uuid;
begin
  select m.gym_id into v_gym from public.miembros m where m.id = p_miembro_id;

  if v_gym is null
    or not (
      privado.tengo_rol(v_gym, 'admin')
      or (privado.tengo_rol(v_gym, 'coach') and privado.es_mi_atleta(v_gym, p_miembro_id))
    )
  then
    raise exception 'Sin permiso para leer esta ficha' using errcode = '42501';
  end if;

  perform privado.auditar(v_gym, 'leer_ficha_salud', 'fichas_salud', p_miembro_id, null, null);

  return query
    select f.condiciones, f.lesiones, f.alergias, f.medicamentos, f.alerta_coach, f.actualizado_en
    from public.fichas_salud f
    where f.miembro_id = p_miembro_id;
end;
$$;

revoke all on function public.leer_ficha_salud(uuid) from public, anon;
grant execute on function public.leer_ficha_salud(uuid) to authenticated;
