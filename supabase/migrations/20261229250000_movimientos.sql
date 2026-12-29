-- F4-06: el catálogo de movimientos y los movimientos de cada WOD.
--
-- Criterio del plan: un WOD se arma escogiendo movimientos del catálogo.
--
-- movimientos: el catálogo es de cada gym. Al crear un gym se carga uno
-- inicial (privado.cargar_movimientos), que el gym amplía. Cada movimiento
-- dice cómo se mide (peso, reps, tiempo, distancia o calorías), para los
-- récords personales de la fase 6. Lo que ya no se usa se desactiva.
--
-- wod_movimientos: qué movimientos lleva cada parte del WOD (calentamiento,
-- fuerza o el WOD), en orden y con su prescripción ("5x5 al 75%", "21-15-9").
-- Se guardan todos juntos con guardar_movimientos_wod().
--
-- Acceso (docs/reglas-de-acceso.md):
--   movimientos: todos los miembros leen; coach y admin crean y editan; el
--     admin borra (si ningún WOD lo usa).
--   wod_movimientos: se leen igual que su WOD (hasta hoy para el atleta);
--     coach y admin los escriben.

create table public.movimientos (
  id uuid primary key default gen_random_uuid(),
  gym_id uuid not null references public.gyms (id) on delete restrict,
  nombre text not null check (char_length(trim(nombre)) between 1 and 80),
  categoria text not null default 'otro'
    check (categoria in ('halterofilia', 'fuerza', 'gimnasticos', 'cardio', 'pesas', 'otro')),
  medida text not null default 'reps' check (medida in ('peso', 'reps', 'tiempo', 'distancia', 'calorias')),
  activo boolean not null default true,
  creado_en timestamptz not null default now(),

  unique (gym_id, id)
);

-- Un nombre una vez por gym, sin importar mayúsculas.
create unique index movimientos_nombre on public.movimientos (gym_id, lower(trim(nombre)));

alter table public.movimientos enable row level security;

revoke all on public.movimientos from anon, authenticated;
grant select, insert, delete on public.movimientos to authenticated;
grant update (nombre, categoria, medida, activo) on public.movimientos to authenticated;

create policy "miembros leen el catálogo de movimientos"
on public.movimientos for select to authenticated
using (privado.mi_miembro(gym_id) is not null);

create policy "staff agrega movimientos"
on public.movimientos for insert to authenticated
with check ((select privado.soy_staff(gym_id)));

create policy "staff edita movimientos"
on public.movimientos for update to authenticated
using ((select privado.soy_staff(gym_id)))
with check ((select privado.soy_staff(gym_id)));

create policy "admin borra movimientos"
on public.movimientos for delete to authenticated
using ((select privado.tengo_rol(gym_id, 'admin')));

-- El catálogo inicial. No pisa lo que el gym ya tenga con el mismo nombre.
create function privado.cargar_movimientos(p_gym_id uuid)
returns void
language sql
security definer
set search_path = ''
as $$
  insert into public.movimientos (gym_id, nombre, categoria, medida)
  select p_gym_id, m.nombre, m.categoria, m.medida
  from (values
    ('Snatch', 'halterofilia', 'peso'),
    ('Power snatch', 'halterofilia', 'peso'),
    ('Hang power snatch', 'halterofilia', 'peso'),
    ('Overhead squat', 'halterofilia', 'peso'),
    ('Clean', 'halterofilia', 'peso'),
    ('Power clean', 'halterofilia', 'peso'),
    ('Hang power clean', 'halterofilia', 'peso'),
    ('Clean and jerk', 'halterofilia', 'peso'),
    ('Push jerk', 'halterofilia', 'peso'),
    ('Split jerk', 'halterofilia', 'peso'),
    ('Thruster', 'halterofilia', 'peso'),
    ('Back squat', 'fuerza', 'peso'),
    ('Front squat', 'fuerza', 'peso'),
    ('Deadlift', 'fuerza', 'peso'),
    ('Romanian deadlift', 'fuerza', 'peso'),
    ('Sumo deadlift high pull', 'fuerza', 'peso'),
    ('Bench press', 'fuerza', 'peso'),
    ('Strict press', 'fuerza', 'peso'),
    ('Push press', 'fuerza', 'peso'),
    ('Walking lunge', 'fuerza', 'reps'),
    ('Pull-up', 'gimnasticos', 'reps'),
    ('Chest to bar', 'gimnasticos', 'reps'),
    ('Bar muscle-up', 'gimnasticos', 'reps'),
    ('Ring muscle-up', 'gimnasticos', 'reps'),
    ('Toes to bar', 'gimnasticos', 'reps'),
    ('Knees to elbows', 'gimnasticos', 'reps'),
    ('Handstand push-up', 'gimnasticos', 'reps'),
    ('Handstand walk', 'gimnasticos', 'distancia'),
    ('Push-up', 'gimnasticos', 'reps'),
    ('Ring dip', 'gimnasticos', 'reps'),
    ('Pistol', 'gimnasticos', 'reps'),
    ('Rope climb', 'gimnasticos', 'reps'),
    ('Air squat', 'gimnasticos', 'reps'),
    ('Sit-up', 'gimnasticos', 'reps'),
    ('Burpee', 'gimnasticos', 'reps'),
    ('Box jump', 'gimnasticos', 'reps'),
    ('Burpee box jump over', 'gimnasticos', 'reps'),
    ('Double unders', 'gimnasticos', 'reps'),
    ('Single unders', 'gimnasticos', 'reps'),
    ('L-sit', 'gimnasticos', 'tiempo'),
    ('Plank', 'gimnasticos', 'tiempo'),
    ('Run', 'cardio', 'distancia'),
    ('Row', 'cardio', 'calorias'),
    ('Assault bike', 'cardio', 'calorias'),
    ('Ski erg', 'cardio', 'calorias'),
    ('Kettlebell swing', 'pesas', 'peso'),
    ('Goblet squat', 'pesas', 'peso'),
    ('Turkish get-up', 'pesas', 'peso'),
    ('Dumbbell snatch', 'pesas', 'peso'),
    ('Dumbbell thruster', 'pesas', 'peso'),
    ('Devil press', 'pesas', 'peso'),
    ('Wall ball', 'pesas', 'reps'),
    ('Farmer carry', 'pesas', 'distancia'),
    ('Sandbag clean', 'pesas', 'peso')
  ) as m (nombre, categoria, medida)
  where not exists (
    select 1 from public.movimientos x
    where x.gym_id = p_gym_id and lower(trim(x.nombre)) = lower(m.nombre)
  );
$$;

revoke all on function privado.cargar_movimientos(uuid) from public, anon, authenticated;

create function privado.catalogo_inicial_gym()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform privado.cargar_movimientos(new.id);
  return null;
end;
$$;

revoke all on function privado.catalogo_inicial_gym() from public, anon, authenticated;

create trigger gyms_catalogo_inicial
after insert on public.gyms
for each row execute function privado.catalogo_inicial_gym();

-- Los gyms que ya existen también reciben el catálogo.
select privado.cargar_movimientos(id) from public.gyms;

create table public.wod_movimientos (
  id uuid primary key default gen_random_uuid(),
  gym_id uuid not null references public.gyms (id) on delete restrict,
  wod_id uuid not null,
  movimiento_id uuid not null,
  parte text not null check (parte in ('calentamiento', 'fuerza', 'wod')),
  orden int not null check (orden between 1 and 50),
  prescripcion text not null default '' check (char_length(prescripcion) <= 200),

  foreign key (gym_id, wod_id) references public.wods (gym_id, id) on delete cascade,
  foreign key (gym_id, movimiento_id) references public.movimientos (gym_id, id) on delete restrict,
  unique (wod_id, parte, orden)
);

create index wod_movimientos_movimiento on public.wod_movimientos (gym_id, movimiento_id);

alter table public.wod_movimientos enable row level security;

revoke all on public.wod_movimientos from anon, authenticated;
grant select, insert, delete on public.wod_movimientos to authenticated;

-- Quien puede leer el WOD (su propia política: hasta hoy para el atleta) lee
-- sus movimientos.
create policy "se leen como su WOD"
on public.wod_movimientos for select to authenticated
using (exists (select 1 from public.wods w where w.id = wod_id and w.gym_id = wod_movimientos.gym_id));

create policy "staff agrega movimientos al WOD"
on public.wod_movimientos for insert to authenticated
with check ((select privado.soy_staff(gym_id)));

create policy "staff quita movimientos del WOD"
on public.wod_movimientos for delete to authenticated
using ((select privado.soy_staff(gym_id)));

-- Reemplaza todos los movimientos de un WOD de una vez, en el orden en que
-- vienen dentro de cada parte. Corre con los permisos de quien llama, así que
-- RLS decide (solo el staff). p_movimientos: [{movimiento_id, parte, prescripcion}].
create function public.guardar_movimientos_wod(p_wod_id uuid, p_movimientos jsonb)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_gym uuid;
begin
  select gym_id into v_gym from public.wods where id = p_wod_id;
  if v_gym is null or not privado.soy_staff(v_gym) then
    raise exception 'Solo el staff del gym cambia los movimientos del WOD' using errcode = '42501';
  end if;
  if jsonb_typeof(coalesce(p_movimientos, '[]')) <> 'array' then
    raise exception 'Los movimientos deben venir en una lista' using errcode = '22023';
  end if;

  delete from public.wod_movimientos where wod_id = p_wod_id;

  insert into public.wod_movimientos (gym_id, wod_id, movimiento_id, parte, orden, prescripcion)
  select v_gym, p_wod_id, (m.e ->> 'movimiento_id')::uuid, m.e ->> 'parte',
         row_number() over (partition by m.e ->> 'parte' order by m.i),
         trim(coalesce(m.e ->> 'prescripcion', ''))
  from jsonb_array_elements(coalesce(p_movimientos, '[]')) with ordinality as m (e, i);
end;
$$;

revoke all on function public.guardar_movimientos_wod(uuid, jsonb) from public, anon;
grant execute on function public.guardar_movimientos_wod(uuid, jsonb) to authenticated;
