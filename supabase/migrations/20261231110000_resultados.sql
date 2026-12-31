-- F7-01, F7-02 y F7-03: el resultado de cada atleta en un WOD.
--
-- F7-01 (criterio del plan: el atleta guarda su resultado del día): tiempo,
-- rondas y repeticiones, peso, un marcador libre (EMOM u "otro"), Rx o Scaled
-- y notas. Un resultado por atleta y WOD: guardarlo otra vez lo corrige.
-- Solo para WOD de hoy o de días anteriores (privado.hoy), como su lectura.
--
-- F7-02 (criterio: un atleta no puede leer el resultado de otro): RLS. El
-- atleta lee los suyos; coach y admin, los de su gym. Nadie escribe la tabla
-- directo: se guarda y se borra con funciones que revisan todo en el servidor.
--
-- F7-03 (historial): la misma lectura, ordenada por fecha del WOD en la app.
--
-- Datos personales: el resultado entra en "descargar mis datos" y se borra
-- cuando el admin aprueba la eliminación de la cuenta (F1-17).

create table public.resultados (
  id uuid primary key default gen_random_uuid(),
  gym_id uuid not null references public.gyms (id) on delete restrict,
  miembro_id uuid not null,
  wod_id uuid not null,
  escala text not null default 'rx' check (escala in ('rx', 'scaled')),
  tiempo_seg int check (tiempo_seg between 1 and 36000),
  rondas int check (rondas between 0 and 1000),
  reps int check (reps between 0 and 10000),
  peso numeric(6, 2) check (peso > 0 and peso <= 1000),
  marcador text check (char_length(trim(marcador)) between 1 and 60),
  notas text not null default '' check (char_length(notas) <= 500),
  creado_en timestamptz not null default now(),
  actualizado_en timestamptz not null default now(),

  unique (wod_id, miembro_id),
  foreign key (gym_id, miembro_id) references public.miembros (gym_id, id) on delete cascade,
  foreign key (gym_id, wod_id) references public.wods (gym_id, id) on delete cascade,
  constraint resultados_con_valor check (
    tiempo_seg is not null or rondas is not null or reps is not null or peso is not null or marcador is not null
  )
);

create index resultados_miembro on public.resultados (miembro_id);
create index resultados_gym_wod on public.resultados (gym_id, wod_id);

alter table public.resultados enable row level security;

-- Supabase da todos los permisos por defecto: se quitan y se da solo la lectura.
revoke all on public.resultados from public, anon, authenticated;
grant select on public.resultados to authenticated;

create policy "el atleta lee sus resultados; coach y admin, los de su gym"
on public.resultados for select to authenticated
using (
  miembro_id = (select privado.mi_miembro(gym_id))
  or (select privado.soy_staff(gym_id))
);

-- ---------------------------------------------------------------------------
-- guardar_resultado: crea o corrige el resultado propio de un WOD.
-- ---------------------------------------------------------------------------
create function public.guardar_resultado(
  p_wod_id uuid,
  p_escala text,
  p_tiempo_seg int,
  p_rondas int,
  p_reps int,
  p_peso numeric,
  p_marcador text,
  p_notas text
)
returns uuid
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_wod public.wods;
  v_miembro uuid;
  v_marcador text := nullif(trim(coalesce(p_marcador, '')), '');
  v_id uuid;
begin
  select * into v_wod from public.wods where id = p_wod_id;
  v_miembro := privado.mi_miembro(v_wod.gym_id);
  if v_wod.id is null or v_miembro is null then
    perform privado.rechazar('sin_permiso', 'El WOD no es de tu gym');
  end if;
  if v_wod.fecha > privado.hoy(v_wod.gym_id) then
    perform privado.rechazar('wod_futuro', 'Ese WOD todavía no se hace');
  end if;
  if p_escala is null or p_escala not in ('rx', 'scaled') then
    perform privado.rechazar('escala_invalida', 'La escala es Rx o Scaled');
  end if;
  if p_tiempo_seg is null and p_rondas is null and p_reps is null and p_peso is null and v_marcador is null then
    perform privado.rechazar('resultado_vacio', 'Anota al menos un dato del resultado');
  end if;

  insert into public.resultados as r
    (gym_id, miembro_id, wod_id, escala, tiempo_seg, rondas, reps, peso, marcador, notas)
  values
    (v_wod.gym_id, v_miembro, v_wod.id, p_escala, p_tiempo_seg, p_rondas, p_reps, p_peso, v_marcador,
     trim(coalesce(p_notas, '')))
  on conflict (wod_id, miembro_id) do update
  set escala = excluded.escala, tiempo_seg = excluded.tiempo_seg, rondas = excluded.rondas,
      reps = excluded.reps, peso = excluded.peso, marcador = excluded.marcador, notas = excluded.notas,
      actualizado_en = now()
  returning r.id into v_id;

  return v_id;
end;
$$;

-- ---------------------------------------------------------------------------
-- borrar_resultado: el atleta borra el suyo; el admin, cualquiera de su gym.
-- ---------------------------------------------------------------------------
create function public.borrar_resultado(p_resultado_id uuid)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_res public.resultados;
begin
  select * into v_res from public.resultados where id = p_resultado_id for update;
  if v_res.id is null
    or not (v_res.miembro_id = privado.mi_miembro(v_res.gym_id) or privado.tengo_rol(v_res.gym_id, 'admin')) then
    perform privado.rechazar('sin_permiso', 'No puedes borrar ese resultado');
  end if;

  delete from public.resultados where id = v_res.id;

  if v_res.miembro_id <> privado.mi_miembro(v_res.gym_id) then
    perform privado.auditar(v_res.gym_id, 'borrar_resultado', 'resultados', v_res.id, to_jsonb(v_res), null);
  end if;
end;
$$;

revoke all on function public.guardar_resultado(uuid, text, int, int, int, numeric, text, text) from public, anon;
revoke all on function public.borrar_resultado(uuid) from public, anon;
grant execute on function public.guardar_resultado(uuid, text, int, int, int, numeric, text, text) to authenticated;
grant execute on function public.borrar_resultado(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Eliminación de datos aprobada: también se van sus resultados.
-- ---------------------------------------------------------------------------
create function privado.borrar_resultados_eliminado()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from public.resultados where miembro_id = new.miembro_id;
  return new;
end;
$$;

revoke all on function privado.borrar_resultados_eliminado() from public, anon, authenticated;

create trigger solicitudes_datos_borrar_resultados
after update of estado on public.solicitudes_datos
for each row
when (new.tipo = 'eliminar' and new.estado = 'resuelta' and old.estado is distinct from 'resuelta')
execute function privado.borrar_resultados_eliminado();

-- ---------------------------------------------------------------------------
-- Descargar mis datos: suma los resultados (antes: membresías y pagos).
-- ---------------------------------------------------------------------------
create or replace function public.exportar_mis_datos(p_gym_id uuid)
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
    ), '[]'::jsonb),
    'resultados', coalesce((
      select jsonb_agg(jsonb_build_object('fecha', w.fecha, 'wod', w.titulo, 'escala', r.escala,
        'tiempo_seg', r.tiempo_seg, 'rondas', r.rondas, 'reps', r.reps, 'peso', r.peso,
        'unidad_peso', w.unidad_peso, 'marcador', r.marcador, 'notas', r.notas) order by w.fecha)
      from public.resultados r
      join public.wods w on w.id = r.wod_id
      where r.miembro_id = v_miembro
    ), '[]'::jsonb)
  );
end;
$$;
