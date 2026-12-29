-- F4-07: biblioteca de WOD y ciclos de programación.
--
-- Criterio del plan: el coach programa un ciclo completo de una vez.
--
-- Biblioteca: un WOD sin fecha. No le toca a ningún día, así que el atleta
-- nunca lo ve (la política de wods compara la fecha con hoy, y una fecha
-- vacía no pasa). El staff lo usa como plantilla con copiar_wod().
--
-- Ciclos: un bloque de varias semanas (por ejemplo, 6 semanas de fuerza) que
-- empieza un lunes. Los WOD de esas fechas se marcan con su ciclo. Con
-- copiar_wod() se llena un día desde la biblioteca o se repite una semana en
-- las siguientes.
--
-- Acceso (docs/reglas-de-acceso.md):
--   ciclos_programacion: coach y admin leen, crean y editan; el admin borra
--     (sus WOD se quedan, sin ciclo). El atleta no los ve.
--   copiar_wod(): solo el staff (corre con los permisos de quien llama).

create table public.ciclos_programacion (
  id uuid primary key default gen_random_uuid(),
  gym_id uuid not null references public.gyms (id) on delete restrict,
  nombre text not null check (char_length(trim(nombre)) between 1 and 80),
  inicio date not null check (extract(isodow from inicio) = 1),
  semanas int not null check (semanas between 1 and 26),
  objetivo text not null default '' check (char_length(objetivo) <= 1000),
  creado_en timestamptz not null default now(),

  unique (gym_id, id)
);

create index ciclos_programacion_gym on public.ciclos_programacion (gym_id, inicio);

alter table public.ciclos_programacion enable row level security;

revoke all on public.ciclos_programacion from anon, authenticated;
grant select, insert, delete on public.ciclos_programacion to authenticated;
grant update (nombre, inicio, semanas, objetivo) on public.ciclos_programacion to authenticated;

create policy "staff lee los ciclos"
on public.ciclos_programacion for select to authenticated
using ((select privado.soy_staff(gym_id)));

create policy "staff crea ciclos"
on public.ciclos_programacion for insert to authenticated
with check ((select privado.soy_staff(gym_id)));

create policy "staff edita ciclos"
on public.ciclos_programacion for update to authenticated
using ((select privado.soy_staff(gym_id)))
with check ((select privado.soy_staff(gym_id)));

create policy "admin borra ciclos"
on public.ciclos_programacion for delete to authenticated
using ((select privado.tengo_rol(gym_id, 'admin')));

-- Los WOD: la fecha es opcional (biblioteca) y pueden ser de un ciclo.
alter table public.wods alter column fecha drop not null;
alter table public.wods add column ciclo_id uuid;
alter table public.wods add constraint wods_gym_id_ciclo_id_fkey
  foreign key (gym_id, ciclo_id) references public.ciclos_programacion (gym_id, id) on delete set null (ciclo_id);
-- Un WOD de la biblioteca no es de ningún ciclo.
alter table public.wods add constraint wods_biblioteca_sin_ciclo check (fecha is not null or ciclo_id is null);
create index wods_ciclo on public.wods (gym_id, ciclo_id) where ciclo_id is not null;

grant update (ciclo_id) on public.wods to authenticated;

-- Un WOD por día y tipo de clase sigue valiendo para los que tienen fecha; la
-- biblioteca guarda los que quiera.
drop index public.wods_uno_por_dia;
create unique index wods_uno_por_dia on public.wods (gym_id, fecha, tipo_clase_id) nulls not distinct
  where fecha is not null;

-- Copia un WOD con sus movimientos a otra fecha (o a la biblioteca, con
-- p_fecha nula). La copia es para el mismo tipo de clase, salvo en la
-- biblioteca, que no tiene. Devuelve el id del WOD nuevo. Si ese día ya hay
-- WOD para el tipo, falla con 23505.
create function public.copiar_wod(p_wod_id uuid, p_fecha date, p_ciclo_id uuid default null)
returns uuid
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_wod public.wods;
  v_nuevo uuid;
begin
  select * into v_wod from public.wods where id = p_wod_id;
  if v_wod.id is null or not privado.soy_staff(v_wod.gym_id) then
    raise exception 'Solo el staff del gym copia WODs' using errcode = '42501';
  end if;

  insert into public.wods (
    gym_id, tipo_clase_id, fecha, ciclo_id, titulo, calentamiento, fuerza_skill, formato, descripcion,
    rx, scaled, time_cap_min, notas, unidad_peso
  ) values (
    v_wod.gym_id,
    case when p_fecha is null then null else v_wod.tipo_clase_id end,
    p_fecha,
    case when p_fecha is null then null else p_ciclo_id end,
    v_wod.titulo, v_wod.calentamiento, v_wod.fuerza_skill, v_wod.formato, v_wod.descripcion,
    v_wod.rx, v_wod.scaled, v_wod.time_cap_min, v_wod.notas, v_wod.unidad_peso
  )
  returning id into v_nuevo;

  insert into public.wod_movimientos (gym_id, wod_id, movimiento_id, parte, orden, prescripcion)
  select gym_id, v_nuevo, movimiento_id, parte, orden, prescripcion
  from public.wod_movimientos
  where wod_id = p_wod_id;

  return v_nuevo;
end;
$$;

revoke all on function public.copiar_wod(uuid, date, uuid) from public, anon;
grant execute on function public.copiar_wod(uuid, date, uuid) to authenticated;
