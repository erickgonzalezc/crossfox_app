-- F7-10 y F7-11: la constancia del atleta y las notas privadas del coach.
--
-- F7-10 (criterio del plan: el atleta ve su racha y cuánto le falta para su
-- meta):
--   metas: cuántas clases al mes quiere venir el atleta. Una sola meta que
--     vale hasta que la cambie (no una por mes).
--   mi_constancia(): las clases a las que asistió este mes, su meta, la racha
--     de semanas seguidas con al menos una clase (la semana en curso no la
--     rompe mientras no termine) y su mejor racha. La racha no se guarda: sale
--     de las reservas con estado asistio.
--
-- F7-11 (criterio: solo coaches y admin las ven): notas_coach. Coach y admin
--   escriben notas sobre un atleta; el que la escribió o el admin la corrigen
--   o la borran. El atleta nunca las lee, y no van en "descargar mis datos"
--   (pendiente de la revisión legal). Se borran con la cuenta (F1-17), igual
--   que su meta.

-- ---------------------------------------------------------------------------
-- metas
-- ---------------------------------------------------------------------------
create table public.metas (
  miembro_id uuid primary key,
  gym_id uuid not null references public.gyms (id) on delete restrict,
  clases_mes int not null check (clases_mes between 1 and 31),
  actualizado_en timestamptz not null default now(),

  foreign key (gym_id, miembro_id) references public.miembros (gym_id, id) on delete cascade
);

alter table public.metas enable row level security;

revoke all on public.metas from public, anon, authenticated;
grant select on public.metas to authenticated;

create policy "el atleta lee su meta; coach y admin, las de su gym"
on public.metas for select to authenticated
using (
  miembro_id = (select privado.mi_miembro(gym_id))
  or (select privado.soy_staff(gym_id))
);

-- Fija o cambia la meta propia; sin número, la quita.
create function public.fijar_meta(p_gym_id uuid, p_clases_mes int)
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
    perform privado.rechazar('sin_permiso', 'No eres miembro de este gym');
  end if;
  if p_clases_mes is null then
    delete from public.metas where miembro_id = v_miembro;
    return;
  end if;
  if p_clases_mes not between 1 and 31 then
    perform privado.rechazar('meta_invalida', 'La meta va de 1 a 31 clases al mes');
  end if;
  insert into public.metas (miembro_id, gym_id, clases_mes)
  values (v_miembro, p_gym_id, p_clases_mes)
  on conflict (miembro_id) do update set clases_mes = excluded.clases_mes, actualizado_en = now();
end;
$$;

-- La constancia propia: clases del mes, meta y rachas.
create function public.mi_constancia(p_gym_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_miembro uuid := privado.mi_miembro(p_gym_id);
  v_hoy date;
  v_semana date;
  v_mes int;
  v_racha int;
  v_mejor int;
begin
  if v_miembro is null then
    perform privado.rechazar('sin_permiso', 'No eres miembro de este gym');
  end if;
  v_hoy := privado.hoy(p_gym_id);
  v_semana := date_trunc('week', v_hoy)::date; -- lunes de esta semana

  select count(*) into v_mes
  from public.reservas r
  where r.miembro_id = v_miembro and r.estado = 'asistio'
    and r.fecha_local between date_trunc('month', v_hoy)::date and v_hoy;

  -- Semanas con asistencia; las seguidas forman un tramo (lunes - 7 días × posición).
  with semanas as (
    select distinct date_trunc('week', r.fecha_local)::date as lunes
    from public.reservas r
    where r.miembro_id = v_miembro and r.estado = 'asistio' and r.fecha_local <= v_hoy
  ),
  tramos as (
    select count(*)::int as largo, max(lunes) as ultima
    from (select lunes, lunes - (7 * row_number() over (order by lunes))::int as grupo from semanas) s
    group by grupo
  )
  select
    coalesce(max(largo) filter (where ultima >= v_semana - 7), 0),
    coalesce(max(largo), 0)
  into v_racha, v_mejor
  from tramos;

  return jsonb_build_object(
    'clases_mes', v_mes,
    'meta', (select m.clases_mes from public.metas m where m.miembro_id = v_miembro),
    'racha_semanas', v_racha,
    'mejor_racha', v_mejor,
    'vino_esta_semana', exists (
      select 1 from public.reservas r
      where r.miembro_id = v_miembro and r.estado = 'asistio' and r.fecha_local between v_semana and v_hoy
    ),
    'dias_quedan_mes', ((date_trunc('month', v_hoy) + interval '1 month')::date - v_hoy) - 1
  );
end;
$$;

revoke all on function public.fijar_meta(uuid, int) from public, anon;
revoke all on function public.mi_constancia(uuid) from public, anon;
grant execute on function public.fijar_meta(uuid, int) to authenticated;
grant execute on function public.mi_constancia(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- notas_coach
-- ---------------------------------------------------------------------------
create table public.notas_coach (
  id uuid primary key default gen_random_uuid(),
  gym_id uuid not null references public.gyms (id) on delete restrict,
  miembro_id uuid not null, -- el atleta del que trata la nota
  autor_id uuid,
  cuerpo text not null check (char_length(trim(cuerpo)) between 1 and 1000),
  creado_en timestamptz not null default now(),
  actualizado_en timestamptz not null default now(),

  foreign key (gym_id, miembro_id) references public.miembros (gym_id, id) on delete cascade,
  foreign key (gym_id, autor_id) references public.miembros (gym_id, id) on delete set null (autor_id)
);

create index notas_coach_miembro on public.notas_coach (miembro_id, creado_en desc);

alter table public.notas_coach enable row level security;

revoke all on public.notas_coach from public, anon, authenticated;
grant select on public.notas_coach to authenticated;

create policy "solo coach y admin leen las notas"
on public.notas_coach for select to authenticated
using ((select privado.soy_staff(gym_id)));

-- Escribe una nota sobre un atleta, o corrige una (p_nota_id): la suya, o cualquiera si es admin.
create function public.guardar_nota_coach(p_miembro_id uuid, p_cuerpo text, p_nota_id uuid default null)
returns uuid
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_gym uuid;
  v_nota public.notas_coach;
  v_cuerpo text := trim(coalesce(p_cuerpo, ''));
  v_id uuid;
begin
  select m.gym_id into v_gym from public.miembros m where m.id = p_miembro_id;
  if v_gym is null or not privado.soy_staff(v_gym) then
    perform privado.rechazar('sin_permiso', 'Solo coach y admin escriben notas');
  end if;
  if char_length(v_cuerpo) not between 1 and 1000 then
    perform privado.rechazar('nota_invalida', 'La nota lleva de 1 a 1000 caracteres');
  end if;

  if p_nota_id is null then
    insert into public.notas_coach (gym_id, miembro_id, autor_id, cuerpo)
    values (v_gym, p_miembro_id, privado.mi_miembro(v_gym), v_cuerpo)
    returning id into v_id;
    return v_id;
  end if;

  select * into v_nota from public.notas_coach where id = p_nota_id and miembro_id = p_miembro_id for update;
  if v_nota.id is null
    or not (v_nota.autor_id = privado.mi_miembro(v_gym) or privado.tengo_rol(v_gym, 'admin')) then
    perform privado.rechazar('sin_permiso', 'Solo quien la escribió o el admin la corrige');
  end if;
  update public.notas_coach set cuerpo = v_cuerpo, actualizado_en = now() where id = v_nota.id;
  return v_nota.id;
end;
$$;

create function public.borrar_nota_coach(p_nota_id uuid)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_nota public.notas_coach;
begin
  select * into v_nota from public.notas_coach where id = p_nota_id for update;
  if v_nota.id is null
    or not (v_nota.autor_id = privado.mi_miembro(v_nota.gym_id) or privado.tengo_rol(v_nota.gym_id, 'admin')) then
    perform privado.rechazar('sin_permiso', 'Solo quien la escribió o el admin la borra');
  end if;
  delete from public.notas_coach where id = v_nota.id;
end;
$$;

revoke all on function public.guardar_nota_coach(uuid, text, uuid) from public, anon;
revoke all on function public.borrar_nota_coach(uuid) from public, anon;
grant execute on function public.guardar_nota_coach(uuid, text, uuid) to authenticated;
grant execute on function public.borrar_nota_coach(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Eliminación de datos aprobada: también su meta y las notas sobre él.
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
  return new;
end;
$$;

-- ---------------------------------------------------------------------------
-- Descargar mis datos: suma la meta (las notas del coach no van).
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
    ), '[]'::jsonb),
    'meta_clases_mes', (select mt.clases_mes from public.metas mt where mt.miembro_id = v_miembro)
  );
end;
$$;
