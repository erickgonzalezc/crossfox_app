-- F4-09: el catálogo del equipamiento del box.
--
-- Qué tiene el box para programar los WOD: barras (de 45 o 35 lb, de 20 o
-- 15 kg), mancuernas, discos, kettlebells, balones y lo demás, con su peso,
-- su unidad y cuántos hay. La unidad del box (gyms.configuracion.unidad_peso,
-- F4-05) la elige el admin en la misma pantalla.
--
-- Acceso (docs/reglas-de-acceso.md):
--   atleta: nada.
--   coach: lee, para programar con lo que hay.
--   admin: lee, crea, edita y borra.

create table public.equipos (
  id uuid primary key default gen_random_uuid(),
  gym_id uuid not null references public.gyms (id) on delete restrict,
  categoria text not null check (categoria in ('barra', 'mancuerna', 'disco', 'kettlebell', 'balon', 'otro')),
  nombre text not null check (char_length(trim(nombre)) between 1 and 80),
  peso numeric(6, 2) check (peso > 0 and peso <= 1000),
  unidad text not null default 'kg' check (unidad in ('kg', 'lb')),
  cantidad int not null default 1 check (cantidad between 0 and 999),
  notas text not null default '' check (char_length(notas) <= 500),
  activo boolean not null default true,
  creado_en timestamptz not null default now(),
  actualizado_en timestamptz not null default now(),

  unique (gym_id, id)
);

create index equipos_gym on public.equipos (gym_id, categoria, peso);

create function privado.tocar_equipo()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.gym_id := old.gym_id; -- un equipo no se cambia de gym
  new.creado_en := old.creado_en;
  new.actualizado_en := now();
  return new;
end;
$$;

revoke all on function privado.tocar_equipo() from public, anon, authenticated;

create trigger equipos_tocar
before update on public.equipos
for each row execute function privado.tocar_equipo();

alter table public.equipos enable row level security;

revoke all on public.equipos from anon, authenticated;
grant select, insert, delete on public.equipos to authenticated;
grant update (categoria, nombre, peso, unidad, cantidad, notas, activo) on public.equipos to authenticated;

create policy "staff lee el equipamiento"
on public.equipos for select to authenticated
using ((select privado.soy_staff(gym_id)));

create policy "admin agrega equipamiento"
on public.equipos for insert to authenticated
with check ((select privado.tengo_rol(gym_id, 'admin')));

create policy "admin edita el equipamiento"
on public.equipos for update to authenticated
using ((select privado.tengo_rol(gym_id, 'admin')))
with check ((select privado.tengo_rol(gym_id, 'admin')));

create policy "admin borra equipamiento"
on public.equipos for delete to authenticated
using ((select privado.tengo_rol(gym_id, 'admin')));
