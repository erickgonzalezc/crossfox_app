-- F4-01 y F4-03: el modelo del WOD y su regla de visibilidad.
--
-- F4-01 (criterio del plan: el coach guarda un WOD completo): fecha, título,
-- calentamiento, fuerza o skill, el WOD con su formato (AMRAP, For Time, EMOM u
-- otro), escalamientos Rx y Scaled, time cap y notas. Un WOD por día y tipo de
-- clase; sin tipo, aplica a todas las clases de ese día.
--
-- F4-03 (criterio: un WOD de mañana no se puede leer, ni con consultas
-- directas): el atleta lee los WOD de hoy y de días anteriores según la hora
-- de Costa Rica calculada en el servidor (privado.hoy). La regla es una
-- política de RLS, no un filtro de la pantalla.
--
-- Acceso (docs/reglas-de-acceso.md):
--   atleta: lee hasta hoy.
--   coach: lee todos (también los futuros), crea y edita.
--   admin: lo mismo, y borra.
-- El catálogo de movimientos (F4-06) y los ciclos (F4-07) llegan después.

create table public.wods (
  id uuid primary key default gen_random_uuid(),
  gym_id uuid not null references public.gyms (id) on delete restrict,
  tipo_clase_id uuid,
  fecha date not null,
  titulo text not null check (char_length(trim(titulo)) between 1 and 120),
  calentamiento text not null default '' check (char_length(calentamiento) <= 4000),
  fuerza_skill text not null default '' check (char_length(fuerza_skill) <= 4000),
  formato text not null default 'otro' check (formato in ('amrap', 'for_time', 'emom', 'otro')),
  descripcion text not null check (char_length(trim(descripcion)) between 1 and 4000),
  rx text not null default '' check (char_length(rx) <= 2000),
  scaled text not null default '' check (char_length(scaled) <= 2000),
  time_cap_min int check (time_cap_min between 1 and 180),
  notas text not null default '' check (char_length(notas) <= 2000),
  creado_por uuid,
  actualizado_por uuid,
  creado_en timestamptz not null default now(),
  actualizado_en timestamptz not null default now(),

  unique (gym_id, id),
  foreign key (gym_id, tipo_clase_id) references public.tipos_clase (gym_id, id) on delete restrict,
  foreign key (gym_id, creado_por) references public.miembros (gym_id, id) on delete set null (creado_por),
  foreign key (gym_id, actualizado_por) references public.miembros (gym_id, id) on delete set null (actualizado_por)
);

-- Un WOD por día y tipo de clase; "sin tipo" cuenta como un valor más.
create unique index wods_uno_por_dia on public.wods (gym_id, fecha, tipo_clase_id) nulls not distinct;

-- Quién lo escribió y cuándo, siempre desde el servidor (no lo manda la app).
create function privado.firmar_wod()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    new.creado_por := privado.mi_miembro(new.gym_id);
    new.creado_en := now();
  else
    new.creado_por := old.creado_por;
    new.creado_en := old.creado_en;
    new.gym_id := old.gym_id; -- un WOD no se cambia de gym
  end if;
  new.actualizado_por := privado.mi_miembro(new.gym_id);
  new.actualizado_en := now();
  return new;
end;
$$;

revoke all on function privado.firmar_wod() from public, anon, authenticated;

create trigger wods_firmar
before insert or update on public.wods
for each row execute function privado.firmar_wod();

alter table public.wods enable row level security;

revoke all on public.wods from anon, authenticated;
grant select, insert, delete on public.wods to authenticated;
grant update (
  tipo_clase_id, fecha, titulo, calentamiento, fuerza_skill, formato, descripcion, rx, scaled, time_cap_min, notas
) on public.wods to authenticated;

-- F4-03: el atleta (también con la cuenta pendiente) ve hasta hoy; el staff, todo.
create policy "miembros leen el WOD hasta hoy; el staff, también los futuros"
on public.wods for select to authenticated
using (
  (select privado.soy_staff(gym_id))
  or (privado.mi_miembro(gym_id) is not null and fecha <= privado.hoy(gym_id))
);

create policy "staff crea WODs"
on public.wods for insert to authenticated
with check ((select privado.soy_staff(gym_id)));

create policy "staff edita WODs"
on public.wods for update to authenticated
using ((select privado.soy_staff(gym_id)))
with check ((select privado.soy_staff(gym_id)));

create policy "admin borra WODs"
on public.wods for delete to authenticated
using ((select privado.tengo_rol(gym_id, 'admin')));
