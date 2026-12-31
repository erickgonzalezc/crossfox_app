-- F7-06, F7-07 y F7-08: el muro del gym.
--
-- F7-06 (criterio del plan: sin consentimiento no se puede publicar su
--   resultado): el consentimiento publicar_resultados, previsto desde F1-08,
--   tiene ahora texto y versión. El atleta lo da o lo retira en su perfil;
--   retirarlo borra del muro sus resultados publicados.
--
-- F7-07 (criterio: los atletas ven el muro en orden cronológico): coach y
--   admin publican noticias, eventos (con fecha) y resultados destacados de
--   atletas que dieron permiso. Todos los miembros del gym leen el muro con
--   muro(), que arma cada publicación con lo justo: el nombre del atleta y su
--   resultado, nunca sus notas. Nadie lee ni escribe las tablas directo.
--
-- F7-08 (criterio: se puede reaccionar y el admin puede ocultar una
--   publicación): una reacción por miembro y publicación (fuego, fuerza o
--   aplauso). El admin oculta o vuelve a mostrar; quien publicó o el admin
--   la borra. Lo oculto solo lo ve el staff, marcado como oculto.
--
-- Sin imágenes por ahora (Storage del plan gratis): queda para después.

-- ---------------------------------------------------------------------------
-- F7-06: el texto del permiso para publicar resultados ya tiene versión.
-- ---------------------------------------------------------------------------
create or replace function privado.version_vigente(p_tipo text)
returns text
language sql
immutable
set search_path = ''
as $$
  select case p_tipo
    when 'descargo' then '2026-12-28'
    when 'datos_salud' then '2026-12-28'
    when 'publicar_resultados' then '2026-12-31'
  end;
$$;

-- ---------------------------------------------------------------------------
-- Tablas
-- ---------------------------------------------------------------------------
create table public.publicaciones (
  id uuid primary key default gen_random_uuid(),
  gym_id uuid not null references public.gyms (id) on delete restrict,
  autor_id uuid,
  tipo text not null check (tipo in ('noticia', 'evento', 'resultado')),
  cuerpo text not null default '' check (char_length(cuerpo) <= 2000),
  fecha_evento date,
  resultado_id uuid references public.resultados (id) on delete cascade,
  oculta boolean not null default false,
  oculta_por uuid,
  oculta_en timestamptz,
  creado_en timestamptz not null default now(),

  unique (gym_id, id),
  foreign key (gym_id, autor_id) references public.miembros (gym_id, id) on delete set null (autor_id),
  foreign key (gym_id, oculta_por) references public.miembros (gym_id, id) on delete set null (oculta_por),
  constraint publicaciones_segun_tipo check (
    (tipo = 'resultado' and resultado_id is not null and fecha_evento is null)
    or (tipo = 'noticia' and resultado_id is null and fecha_evento is null and char_length(trim(cuerpo)) >= 1)
    or (tipo = 'evento' and resultado_id is null and fecha_evento is not null and char_length(trim(cuerpo)) >= 1)
  )
);

create index publicaciones_gym_creado on public.publicaciones (gym_id, creado_en desc);
-- Un resultado se destaca una sola vez.
create unique index publicaciones_un_resultado on public.publicaciones (resultado_id) where resultado_id is not null;

create table public.reacciones (
  publicacion_id uuid not null,
  miembro_id uuid not null,
  gym_id uuid not null,
  tipo text not null check (tipo in ('fuego', 'fuerza', 'aplauso')),
  creado_en timestamptz not null default now(),

  primary key (publicacion_id, miembro_id),
  foreign key (gym_id, publicacion_id) references public.publicaciones (gym_id, id) on delete cascade,
  foreign key (gym_id, miembro_id) references public.miembros (gym_id, id) on delete cascade
);

create index reacciones_miembro on public.reacciones (miembro_id);

alter table public.publicaciones enable row level security;
alter table public.reacciones enable row level security;
-- Sin permisos de tabla: todo pasa por las funciones de abajo.
revoke all on public.publicaciones from public, anon, authenticated;
revoke all on public.reacciones from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- publicar_en_muro: coach y admin publican.
-- ---------------------------------------------------------------------------
create function public.publicar_en_muro(
  p_gym_id uuid,
  p_tipo text,
  p_cuerpo text,
  p_fecha_evento date default null,
  p_resultado_id uuid default null
)
returns uuid
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_cuerpo text := trim(coalesce(p_cuerpo, ''));
  v_res public.resultados;
  v_id uuid;
begin
  if not privado.soy_staff(p_gym_id) then
    perform privado.rechazar('sin_permiso', 'Solo coach y admin publican en el muro');
  end if;
  if p_tipo is null or p_tipo not in ('noticia', 'evento', 'resultado') then
    perform privado.rechazar('tipo_invalido', 'La publicación es noticia, evento o resultado');
  end if;
  if char_length(v_cuerpo) > 2000 then
    perform privado.rechazar('texto_largo', 'El texto llega hasta 2000 caracteres');
  end if;

  if p_tipo = 'resultado' then
    select * into v_res from public.resultados where id = p_resultado_id and gym_id = p_gym_id;
    if v_res.id is null then
      perform privado.rechazar('sin_resultado', 'El resultado no es de este gym');
    end if;
    if not privado.tiene_consentimiento(v_res.miembro_id, 'publicar_resultados') then
      perform privado.rechazar('sin_consentimiento', 'El atleta no dio permiso para publicar sus resultados');
    end if;
    if exists (select 1 from public.publicaciones where resultado_id = v_res.id) then
      perform privado.rechazar('ya_publicado', 'Ese resultado ya está en el muro');
    end if;
  else
    if v_cuerpo = '' then
      perform privado.rechazar('sin_texto', 'Escribe el texto de la publicación');
    end if;
    if p_tipo = 'evento' and p_fecha_evento is null then
      perform privado.rechazar('sin_fecha', 'El evento necesita una fecha');
    end if;
  end if;

  -- clock_timestamp: dos publicaciones seguidas no quedan con la misma hora.
  insert into public.publicaciones (gym_id, autor_id, tipo, cuerpo, fecha_evento, resultado_id, creado_en)
  values (
    p_gym_id, privado.mi_miembro(p_gym_id), p_tipo, v_cuerpo,
    case when p_tipo = 'evento' then p_fecha_evento end,
    case when p_tipo = 'resultado' then v_res.id end,
    clock_timestamp()
  )
  returning id into v_id;
  return v_id;
end;
$$;

-- ---------------------------------------------------------------------------
-- borrar_publicacion: quien la publicó o el admin.
-- ---------------------------------------------------------------------------
create function public.borrar_publicacion(p_publicacion_id uuid)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_pub public.publicaciones;
begin
  select * into v_pub from public.publicaciones where id = p_publicacion_id for update;
  if v_pub.id is null
    or not (v_pub.autor_id = privado.mi_miembro(v_pub.gym_id) or privado.tengo_rol(v_pub.gym_id, 'admin')) then
    perform privado.rechazar('sin_permiso', 'Solo quien la publicó o el admin la borra');
  end if;
  delete from public.publicaciones where id = v_pub.id;
  if v_pub.autor_id is distinct from privado.mi_miembro(v_pub.gym_id) then
    perform privado.auditar(v_pub.gym_id, 'borrar_publicacion', 'publicaciones', v_pub.id, to_jsonb(v_pub), null);
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- ocultar_publicacion (F7-08): el admin la oculta o la vuelve a mostrar.
-- ---------------------------------------------------------------------------
create function public.ocultar_publicacion(p_publicacion_id uuid, p_oculta boolean)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_pub public.publicaciones;
begin
  select * into v_pub from public.publicaciones where id = p_publicacion_id for update;
  if v_pub.id is null or not privado.tengo_rol(v_pub.gym_id, 'admin') then
    perform privado.rechazar('sin_permiso', 'Solo el admin oculta publicaciones');
  end if;
  update public.publicaciones
  set oculta = coalesce(p_oculta, true),
      oculta_por = case when coalesce(p_oculta, true) then privado.mi_miembro(v_pub.gym_id) end,
      oculta_en = case when coalesce(p_oculta, true) then now() end
  where id = v_pub.id;
  perform privado.auditar(v_pub.gym_id, case when coalesce(p_oculta, true) then 'ocultar_publicacion' else 'mostrar_publicacion' end,
    'publicaciones', v_pub.id, null, null);
end;
$$;

-- ---------------------------------------------------------------------------
-- reaccionar (F7-08): una reacción por miembro; sin tipo, la quita.
-- ---------------------------------------------------------------------------
create function public.reaccionar(p_publicacion_id uuid, p_tipo text)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_pub public.publicaciones;
  v_miembro uuid;
begin
  select * into v_pub from public.publicaciones where id = p_publicacion_id;
  v_miembro := privado.mi_miembro(v_pub.gym_id);
  if v_pub.id is null or v_miembro is null or v_pub.oculta then
    perform privado.rechazar('sin_permiso', 'No puedes reaccionar a esa publicación');
  end if;
  if p_tipo is null then
    delete from public.reacciones where publicacion_id = v_pub.id and miembro_id = v_miembro;
    return;
  end if;
  if p_tipo not in ('fuego', 'fuerza', 'aplauso') then
    perform privado.rechazar('reaccion_invalida', 'Esa reacción no existe');
  end if;
  insert into public.reacciones (publicacion_id, miembro_id, gym_id, tipo)
  values (v_pub.id, v_miembro, v_pub.gym_id, p_tipo)
  on conflict (publicacion_id, miembro_id) do update set tipo = excluded.tipo, creado_en = now();
end;
$$;

-- ---------------------------------------------------------------------------
-- muro: las publicaciones del gym, de la más nueva a la más vieja.
-- p_antes pide las anteriores a esa fecha (para "ver más").
-- ---------------------------------------------------------------------------
create function public.muro(p_gym_id uuid, p_antes timestamptz default null, p_limite int default 20)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_miembro uuid := privado.mi_miembro(p_gym_id);
  v_staff boolean := privado.soy_staff(p_gym_id);
begin
  if v_miembro is null then
    perform privado.rechazar('sin_permiso', 'No eres miembro de este gym');
  end if;

  return coalesce((
    select jsonb_agg(fila order by (fila ->> 'creado_en')::timestamptz desc, fila ->> 'id')
    from (
      select jsonb_build_object(
        'id', p.id,
        'tipo', p.tipo,
        'cuerpo', p.cuerpo,
        'fecha_evento', p.fecha_evento,
        'creado_en', p.creado_en,
        'oculta', p.oculta,
        'autor_id', p.autor_id,
        'autor', nullif(trim(coalesce(au.nombre, '') || ' ' || coalesce(au.apellidos, '')), ''),
        'resultado', case when r.id is not null then jsonb_build_object(
          'atleta', nullif(trim(coalesce(atl.nombre, '') || ' ' || coalesce(atl.apellidos, '')), ''),
          'wod', w.titulo, 'fecha', w.fecha, 'formato', w.formato, 'unidad_peso', w.unidad_peso,
          'escala', r.escala, 'tiempo_seg', r.tiempo_seg, 'rondas', r.rondas, 'reps', r.reps,
          'peso', r.peso, 'marcador', r.marcador
        ) end,
        'reacciones', (
          select jsonb_build_object(
            'fuego', count(*) filter (where re.tipo = 'fuego'),
            'fuerza', count(*) filter (where re.tipo = 'fuerza'),
            'aplauso', count(*) filter (where re.tipo = 'aplauso')
          )
          from public.reacciones re where re.publicacion_id = p.id
        ),
        'mia', (select re.tipo from public.reacciones re where re.publicacion_id = p.id and re.miembro_id = v_miembro)
      ) as fila
      from public.publicaciones p
      left join public.miembros au on au.id = p.autor_id
      left join public.resultados r on r.id = p.resultado_id
      left join public.miembros atl on atl.id = r.miembro_id
      left join public.wods w on w.id = r.wod_id
      where p.gym_id = p_gym_id
        and (v_staff or not p.oculta)
        and (p_antes is null or p.creado_en < p_antes)
        -- Por si acaso: un resultado sin permiso vigente no se muestra.
        and (p.tipo <> 'resultado' or privado.tiene_consentimiento(r.miembro_id, 'publicar_resultados'))
      order by p.creado_en desc, p.id
      limit least(greatest(coalesce(p_limite, 20), 1), 50)
    ) x
  ), '[]'::jsonb);
end;
$$;

-- ---------------------------------------------------------------------------
-- resultados_publicables: para Clases → Resultados, qué resultados de un día
-- se pueden destacar (el atleta dio permiso) y cuáles ya están en el muro.
-- ---------------------------------------------------------------------------
create function public.resultados_publicables(p_gym_id uuid, p_fecha date)
returns table (resultado_id uuid, puede boolean, publicacion_id uuid)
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
  select r.id, privado.tiene_consentimiento(r.miembro_id, 'publicar_resultados'), p.id
  from public.resultados r
  join public.wods w on w.id = r.wod_id
  left join public.publicaciones p on p.resultado_id = r.id
  where r.gym_id = p_gym_id and w.fecha = p_fecha;
end;
$$;

revoke all on function public.publicar_en_muro(uuid, text, text, date, uuid) from public, anon;
revoke all on function public.borrar_publicacion(uuid) from public, anon;
revoke all on function public.ocultar_publicacion(uuid, boolean) from public, anon;
revoke all on function public.reaccionar(uuid, text) from public, anon;
revoke all on function public.muro(uuid, timestamptz, int) from public, anon;
revoke all on function public.resultados_publicables(uuid, date) from public, anon;
grant execute on function public.publicar_en_muro(uuid, text, text, date, uuid) to authenticated;
grant execute on function public.borrar_publicacion(uuid) to authenticated;
grant execute on function public.ocultar_publicacion(uuid, boolean) to authenticated;
grant execute on function public.reaccionar(uuid, text) to authenticated;
grant execute on function public.muro(uuid, timestamptz, int) to authenticated;
grant execute on function public.resultados_publicables(uuid, date) to authenticated;

-- ---------------------------------------------------------------------------
-- F7-06: retirar el permiso borra del muro sus resultados publicados.
-- (Misma función de F1-08; solo se suma ese borrado.)
-- ---------------------------------------------------------------------------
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

  if p_tipo = 'publicar_resultados' then
    delete from public.publicaciones p
    using public.resultados r
    where p.resultado_id = r.id and r.miembro_id = v_miembro;
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- Eliminación de datos aprobada: también sus reacciones. Sus resultados
-- publicados se van con sus resultados (on delete cascade).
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
  return new;
end;
$$;

-- ---------------------------------------------------------------------------
-- Descargar mis datos: suma sus reacciones en el muro.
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
    ), '[]'::jsonb)
  );
end;
$$;
