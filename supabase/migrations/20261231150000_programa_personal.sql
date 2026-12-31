-- F4-10: programa personal (plan "Strong program").
--
-- Criterio del plan: un atleta con plan de programa personal ve su WOD del día
-- y registra su resultado; los demás atletas no lo ven.
--
-- Un plan puede incluir programación propia (planes.programa_personal). Va a
-- las mismas clases que los demás; lo distinto es su entrenamiento. El coach
-- le escribe un WOD de ese día solo para él: un WOD normal con miembro_id.
-- Así sirven los movimientos, los resultados, el muro y la copia sin señal.
--
-- Acceso (docs/reglas-de-acceso.md):
--   atleta: lee el WOD general hasta hoy y, de los personales, solo el suyo.
--   coach y admin: leen y escriben todos, también los futuros. Solo el admin borra.

-- ---------------------------------------------------------------------------
-- planes: si incluye programa personal. Como es_pase, se elige al crearlo y no
-- cambia después, para que las membresías ya vendidas no cambien de sentido.
-- ---------------------------------------------------------------------------
alter table public.planes add column programa_personal boolean not null default false;

grant insert (programa_personal) on public.planes to authenticated;

-- ---------------------------------------------------------------------------
-- wods: el WOD personal de un atleta. Tiene fecha, no es de un tipo de clase
-- ni de un ciclo, y no se pasa a otro atleta (miembro_id no se puede editar).
-- ---------------------------------------------------------------------------
alter table public.wods add column miembro_id uuid;
alter table public.wods add constraint wods_gym_id_miembro_id_fkey
  foreign key (gym_id, miembro_id) references public.miembros (gym_id, id) on delete cascade;
alter table public.wods add constraint wods_personal_con_fecha check (
  miembro_id is null or (fecha is not null and tipo_clase_id is null and ciclo_id is null)
);
create index wods_personal on public.wods (gym_id, miembro_id, fecha) where miembro_id is not null;

-- Un WOD por día y tipo de clase, ahora también por atleta: el general del día
-- y el personal de cada atleta conviven.
drop index public.wods_uno_por_dia;
create unique index wods_uno_por_dia on public.wods (gym_id, fecha, tipo_clase_id, miembro_id) nulls not distinct
  where fecha is not null;

-- El atleta ve los generales hasta hoy y su personal hasta hoy. Los movimientos
-- del WOD (wod_movimientos) se leen como su WOD, así que siguen esta regla.
drop policy "miembros leen el WOD hasta hoy; el staff, también los futuros" on public.wods;
create policy "miembros leen el WOD hasta hoy (el personal, solo el suyo); el staff, todos"
on public.wods for select to authenticated
using (
  (select privado.soy_staff(gym_id))
  or (
    privado.mi_miembro(gym_id) is not null
    and fecha <= privado.hoy(gym_id)
    and (miembro_id is null or miembro_id = privado.mi_miembro(gym_id))
  )
);

-- ---------------------------------------------------------------------------
-- copiar_wod: la copia de un WOD personal a otra fecha sigue siendo del mismo
-- atleta; a la biblioteca va sin atleta.
-- ---------------------------------------------------------------------------
create or replace function public.copiar_wod(p_wod_id uuid, p_fecha date, p_ciclo_id uuid default null)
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
    gym_id, tipo_clase_id, fecha, ciclo_id, miembro_id, titulo, calentamiento, fuerza_skill, formato, descripcion,
    rx, scaled, time_cap_min, notas, unidad_peso
  ) values (
    v_wod.gym_id,
    case when p_fecha is null then null else v_wod.tipo_clase_id end,
    p_fecha,
    case when p_fecha is null or v_wod.miembro_id is not null then null else p_ciclo_id end,
    case when p_fecha is null then null else v_wod.miembro_id end,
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

-- ---------------------------------------------------------------------------
-- guardar_resultado: el WOD personal solo lo anota su atleta. Además, un WOD
-- de la biblioteca (sin fecha) no se anota: no es de ningún día.
-- ---------------------------------------------------------------------------
create or replace function public.guardar_resultado(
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
  if v_wod.id is null or v_miembro is null or v_wod.fecha is null
     or (v_wod.miembro_id is not null and v_wod.miembro_id <> v_miembro) then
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
-- atletas_con_programa: para el editor de WOD, los atletas con una membresía
-- vigente ese día cuyo plan incluye programa personal.
-- ---------------------------------------------------------------------------
create function public.atletas_con_programa(p_gym_id uuid, p_fecha date)
returns table (miembro_id uuid, nombre text, apellidos text, plan_nombre text)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not privado.soy_staff(p_gym_id) then
    perform privado.rechazar('sin_permiso', 'Solo coach y admin');
  end if;
  return query
  select distinct on (mi.id) mi.id, mi.nombre, mi.apellidos, m.plan_nombre
  from public.membresias m
  join public.planes p on p.id = m.plan_id
  join public.miembros mi on mi.id = m.miembro_id
  where m.gym_id = p_gym_id
    and p.programa_personal
    and m.estado = 'vigente'
    and p_fecha between m.inicio and m.fin
    and mi.estado = 'activo'
  order by mi.id, m.inicio desc;
end;
$$;

revoke all on function public.atletas_con_programa(uuid, date) from public, anon;
grant execute on function public.atletas_con_programa(uuid, date) to authenticated;

-- ---------------------------------------------------------------------------
-- Eliminación de datos aprobada: también su programa personal (sus WOD).
-- ---------------------------------------------------------------------------
create or replace function privado.borrar_resultados_eliminado()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from public.resultados where miembro_id = new.miembro_id;
  delete from public.records_personales where miembro_id = new.miembro_id;
  delete from public.metas where miembro_id = new.miembro_id;
  delete from public.notas_coach where miembro_id = new.miembro_id;
  delete from public.reacciones where miembro_id = new.miembro_id;
  delete from public.wods where miembro_id = new.miembro_id;
  return new;
end;
$$;

-- ---------------------------------------------------------------------------
-- Descargar mis datos: suma su programa personal.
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
        'unidad_peso', w.unidad_peso, 'marcador', r.marcador, 'notas', r.notas,
        'en_el_muro', exists (select 1 from public.publicaciones pu where pu.resultado_id = r.id)) order by w.fecha)
      from public.resultados r
      join public.wods w on w.id = r.wod_id
      where r.miembro_id = v_miembro
    ), '[]'::jsonb),
    'records', coalesce((
      select jsonb_agg(jsonb_build_object('fecha', rp.fecha, 'movimiento', mv.nombre,
        'repeticiones', rp.repeticiones, 'valor', rp.valor, 'unidad', rp.unidad, 'notas', rp.notas)
        order by mv.nombre, rp.fecha)
      from public.records_personales rp
      join public.movimientos mv on mv.id = rp.movimiento_id
      where rp.miembro_id = v_miembro
    ), '[]'::jsonb),
    'meta_clases_mes', (select mt.clases_mes from public.metas mt where mt.miembro_id = v_miembro),
    'reacciones', coalesce((
      select jsonb_agg(jsonb_build_object('fecha', re.creado_en, 'reaccion', re.tipo) order by re.creado_en)
      from public.reacciones re where re.miembro_id = v_miembro
    ), '[]'::jsonb),
    -- Hasta hoy, como los ve en la app: los futuros todavía no los conoce.
    'programa_personal', coalesce((
      select jsonb_agg(jsonb_build_object('fecha', w.fecha, 'titulo', w.titulo, 'formato', w.formato,
        'calentamiento', w.calentamiento, 'fuerza_skill', w.fuerza_skill, 'wod', w.descripcion,
        'rx', w.rx, 'scaled', w.scaled, 'notas', w.notas) order by w.fecha)
      from public.wods w
      where w.miembro_id = v_miembro and w.fecha <= privado.hoy(p_gym_id)
    ), '[]'::jsonb)
  );
end;
$$;
