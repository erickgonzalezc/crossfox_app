-- F7-04 y F7-09: récords personales por movimiento y su progreso.
--
-- F7-04 (criterio del plan: se muestra la evolución de un movimiento): el
-- atleta anota sus marcas de un movimiento del catálogo del gym, con la fecha.
-- Cómo se mide sale del movimiento (movimientos.medida):
--   peso: kilos o libras, y a cuántas repeticiones (1 = 1RM, 3 = 3RM, ...).
--   reps: repeticiones; tiempo: segundos; distancia: metros; calorías.
-- El récord no se guarda aparte: es la mejor marca (la app lo calcula).
--
-- F7-09: la calculadora de porcentajes usa el mejor 1RM; no necesita tablas.
--
-- Acceso (docs/reglas-de-acceso.md): el atleta lee y escribe las suyas (por
-- función, nadie escribe la tabla directo); coach y admin leen las de su gym.
-- Entran en "descargar mis datos" y se borran con la cuenta (F1-17).

create table public.records_personales (
  id uuid primary key default gen_random_uuid(),
  gym_id uuid not null references public.gyms (id) on delete restrict,
  miembro_id uuid not null,
  movimiento_id uuid not null,
  fecha date not null check (fecha >= date '2000-01-01'),
  repeticiones int check (repeticiones between 1 and 50),
  valor numeric(8, 2) not null check (valor > 0 and valor < 100000),
  unidad text not null check (unidad in ('kg', 'lb', 'reps', 'seg', 'm', 'cal')),
  notas text not null default '' check (char_length(notas) <= 300),
  creado_en timestamptz not null default now(),

  foreign key (gym_id, miembro_id) references public.miembros (gym_id, id) on delete cascade,
  -- Un movimiento con marcas no se borra: se desactiva.
  foreign key (gym_id, movimiento_id) references public.movimientos (gym_id, id) on delete restrict,
  -- Las repeticiones son solo de las marcas de peso.
  constraint records_repeticiones_de_peso check ((unidad in ('kg', 'lb')) = (repeticiones is not null))
);

create index records_miembro_movimiento on public.records_personales (miembro_id, movimiento_id, fecha);

alter table public.records_personales enable row level security;

-- Supabase da todos los permisos por defecto: se quitan y se da solo la lectura.
revoke all on public.records_personales from public, anon, authenticated;
grant select on public.records_personales to authenticated;

create policy "el atleta lee sus marcas; coach y admin, las de su gym"
on public.records_personales for select to authenticated
using (
  miembro_id = (select privado.mi_miembro(gym_id))
  or (select privado.soy_staff(gym_id))
);

-- ---------------------------------------------------------------------------
-- guardar_marca: anota una marca propia o corrige una (p_id).
-- ---------------------------------------------------------------------------
create function public.guardar_marca(
  p_movimiento_id uuid,
  p_fecha date,
  p_repeticiones int,
  p_valor numeric,
  p_unidad text,
  p_notas text,
  p_id uuid default null
)
returns uuid
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_mov public.movimientos;
  v_miembro uuid;
  v_id uuid;
begin
  select * into v_mov from public.movimientos where id = p_movimiento_id;
  v_miembro := privado.mi_miembro(v_mov.gym_id);
  if v_mov.id is null or v_miembro is null then
    perform privado.rechazar('sin_permiso', 'El movimiento no es de tu gym');
  end if;
  if p_fecha is null or p_fecha > privado.hoy(v_mov.gym_id) then
    perform privado.rechazar('fecha_invalida', 'La fecha no puede ser futura');
  end if;
  -- La unidad tiene que ser la de cómo se mide el movimiento.
  if p_unidad is null or not (
    (v_mov.medida = 'peso' and p_unidad in ('kg', 'lb'))
    or (v_mov.medida = 'reps' and p_unidad = 'reps')
    or (v_mov.medida = 'tiempo' and p_unidad = 'seg')
    or (v_mov.medida = 'distancia' and p_unidad = 'm')
    or (v_mov.medida = 'calorias' and p_unidad = 'cal')
  ) then
    perform privado.rechazar('unidad_invalida', 'La unidad no corresponde al movimiento');
  end if;

  if p_id is null then
    insert into public.records_personales (gym_id, miembro_id, movimiento_id, fecha, repeticiones, valor, unidad, notas)
    values (v_mov.gym_id, v_miembro, v_mov.id, p_fecha, p_repeticiones, p_valor, p_unidad, trim(coalesce(p_notas, '')))
    returning id into v_id;
  else
    update public.records_personales
    set movimiento_id = v_mov.id, fecha = p_fecha, repeticiones = p_repeticiones, valor = p_valor,
        unidad = p_unidad, notas = trim(coalesce(p_notas, ''))
    where id = p_id and miembro_id = v_miembro
    returning id into v_id;
    if v_id is null then
      perform privado.rechazar('sin_permiso', 'Esa marca no es tuya');
    end if;
  end if;

  return v_id;
end;
$$;

-- ---------------------------------------------------------------------------
-- borrar_marca: solo el atleta borra las suyas.
-- ---------------------------------------------------------------------------
create function public.borrar_marca(p_id uuid)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_borradas int;
begin
  delete from public.records_personales r
  where r.id = p_id and r.miembro_id = privado.mi_miembro(r.gym_id);
  get diagnostics v_borradas = row_count;
  if v_borradas = 0 then
    perform privado.rechazar('sin_permiso', 'Esa marca no es tuya');
  end if;
end;
$$;

revoke all on function public.guardar_marca(uuid, date, int, numeric, text, text, uuid) from public, anon;
revoke all on function public.borrar_marca(uuid) from public, anon;
grant execute on function public.guardar_marca(uuid, date, int, numeric, text, text, uuid) to authenticated;
grant execute on function public.borrar_marca(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Eliminación de datos aprobada: además de los resultados (F7-01), las marcas.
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
  return new;
end;
$$;

-- ---------------------------------------------------------------------------
-- Descargar mis datos: suma las marcas (antes: membresías, pagos y resultados).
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
    ), '[]'::jsonb),
    'records', coalesce((
      select jsonb_agg(jsonb_build_object('fecha', rp.fecha, 'movimiento', mv.nombre,
        'repeticiones', rp.repeticiones, 'valor', rp.valor, 'unidad', rp.unidad, 'notas', rp.notas)
        order by mv.nombre, rp.fecha)
      from public.records_personales rp
      join public.movimientos mv on mv.id = rp.movimiento_id
      where rp.miembro_id = v_miembro
    ), '[]'::jsonb)
  );
end;
$$;
