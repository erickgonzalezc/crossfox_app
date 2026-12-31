-- F6-01 y F6-03: las cifras del mes para el admin y los atletas que dejaron de
-- venir.
--
-- F6-03 (criterio del plan: aparece la lista de atletas sin asistir en las
-- últimas semanas). atletas_sin_venir(gym, días) da los atletas activos con un
-- plan vigente (activo o por vencer; no los congelados) que no han venido en
-- esos días. Se cuenta desde la última clase a la que asistieron o, si nunca
-- vinieron, desde que crearon la cuenta: así no sale alguien que se unió ayer.
-- La ve el staff (coach y admin), igual que la lista de atletas (F3-09).
--
-- F6-01 (criterio del plan: el admin ve las cifras del mes actual).
-- resumen_mes(gym, mes) da, en un jsonb, las clases ya dadas del mes y su
-- ocupación (en total y por clase: tipo y hora), las asistencias y los no-show,
-- los ingresos aprobados por moneda, los planes por vencer y vencidos, y
-- cuántos dejaron de venir. Solo el admin: incluye los ingresos.
--
-- Las dos solo leen; corren con security definer para contar en la base en
-- lugar de bajar todas las reservas al celular.

create function public.atletas_sin_venir(p_gym_id uuid, p_dias int default 14)
returns table (
  miembro_id uuid,
  nombre text,
  apellidos text,
  ultima_asistencia date,
  dias_sin_venir int,
  proxima_reserva date
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_hoy date := privado.hoy(p_gym_id);
begin
  if not privado.soy_staff(p_gym_id) then
    perform privado.rechazar('sin_permiso', 'Solo el staff del gym ve quién dejó de venir');
  end if;
  if p_dias is null or p_dias not between 7 and 90 then
    perform privado.rechazar('dias_invalidos', 'Los días van de 7 a 90');
  end if;

  return query
    select
      mi.id,
      mi.nombre,
      mi.apellidos,
      u.fecha,
      v_hoy - coalesce(u.fecha, (mi.creado_en at time zone g.zona_horaria)::date),
      p.fecha
    from public.miembros mi
    join public.gyms g on g.id = mi.gym_id
    join public.estado_membresias(p_gym_id) e on e.miembro_id = mi.id
    left join lateral (
      select max(r.fecha_local) as fecha
      from public.reservas r
      where r.miembro_id = mi.id and r.estado = 'asistio'
    ) u on true
    left join lateral (
      select min(r.fecha_local) as fecha
      from public.reservas r
      where r.miembro_id = mi.id and r.estado in ('reservada', 'en_espera') and r.fecha_local >= v_hoy
    ) p on true
    where mi.gym_id = p_gym_id
      and mi.estado = 'activo'
      and 'atleta' = any (mi.roles)
      and e.estado in ('activa', 'por_vencer')
      and coalesce(u.fecha, (mi.creado_en at time zone g.zona_horaria)::date) <= v_hoy - p_dias
    order by u.fecha nulls first, mi.nombre;
end;
$$;

create function public.resumen_mes(p_gym_id uuid, p_mes date)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_hoy date := privado.hoy(p_gym_id);
  v_desde date := date_trunc('month', p_mes)::date;
  v_hasta date := (date_trunc('month', p_mes) + interval '1 month - 1 day')::date;
  v_zona text;
  v_clases jsonb;
  v_por_clase jsonb;
  v_ingresos jsonb;
  v_planes jsonb;
begin
  if not privado.tengo_rol(p_gym_id, 'admin') then
    perform privado.rechazar('sin_permiso', 'Solo el admin del gym ve el resumen');
  end if;
  select g.zona_horaria into v_zona from public.gyms g where g.id = p_gym_id;

  -- Las clases ya empezadas del mes (no las canceladas) y sus reservas.
  with por_sesion as (
    select
      t.nombre as tipo,
      to_char(s.inicia_en at time zone v_zona, 'HH24:MI') as hora,
      s.cupo,
      count(r.id) filter (where r.estado in ('reservada', 'asistio', 'no_show')) as ocupados,
      count(r.id) filter (where r.estado = 'asistio') as asistieron,
      count(r.id) filter (where r.estado = 'no_show') as no_shows
    from public.sesiones s
    join public.tipos_clase t on t.gym_id = s.gym_id and t.id = s.tipo_clase_id
    left join public.reservas r on r.sesion_id = s.id
    where s.gym_id = p_gym_id
      and s.estado = 'programada'
      and s.fecha_local between v_desde and v_hasta
      and s.inicia_en <= now()
    group by s.id, t.nombre
  ),
  por_clase as (
    select tipo, hora, count(*) as clases, sum(cupo) as cupos, sum(ocupados) as ocupados
    from por_sesion
    group by tipo, hora
  )
  select
    (select jsonb_build_object(
       'clases', count(*),
       'cupos', coalesce(sum(cupo), 0),
       'ocupados', coalesce(sum(ocupados), 0),
       'asistieron', coalesce(sum(asistieron), 0),
       'no_shows', coalesce(sum(no_shows), 0)
     ) from por_sesion),
    (select coalesce(jsonb_agg(to_jsonb(c) order by c.hora, c.tipo), '[]'::jsonb) from por_clase c)
  into v_clases, v_por_clase;

  select coalesce(jsonb_agg(to_jsonb(x) order by x.moneda), '[]'::jsonb) into v_ingresos
  from (
    select p.moneda, sum(p.monto) as total, count(*) as pagos
    from public.pagos p
    where p.gym_id = p_gym_id and p.estado = 'aprobado' and p.fecha_pago between v_desde and v_hasta
    group by p.moneda
  ) x;

  select jsonb_build_object(
    'activos', count(*) filter (where e.estado in ('activa', 'por_vencer', 'congelada')),
    'por_vencer', count(*) filter (where e.estado = 'por_vencer'),
    'vencieron', count(*) filter (where e.estado = 'vencida' and e.vencio_el between v_desde and v_hasta)
  ) into v_planes
  from public.estado_membresias(p_gym_id) e
  join public.miembros mi on mi.id = e.miembro_id
  where mi.estado = 'activo' and 'atleta' = any (mi.roles);

  return jsonb_build_object(
    'desde', v_desde,
    'hasta', v_hasta,
    'hoy', v_hoy,
    'clases', v_clases,
    'por_clase', v_por_clase,
    'ingresos', v_ingresos,
    'planes', v_planes,
    'sin_venir', (select count(*) from public.atletas_sin_venir(p_gym_id, 14))
  );
end;
$$;

revoke all on function public.atletas_sin_venir(uuid, int) from public, anon;
revoke all on function public.resumen_mes(uuid, date) from public, anon;
grant execute on function public.atletas_sin_venir(uuid, int) to authenticated;
grant execute on function public.resumen_mes(uuid, date) to authenticated;
