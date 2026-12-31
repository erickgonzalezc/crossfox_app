-- F6-10: retención por cohorte. Criterio del plan: el admin ve la curva de
-- permanencia por cohorte.
--
-- Una cohorte son los atletas que empezaron en el mismo mes: el mes de su
-- primera membresía. Un atleta "sigue" en un mes si alguna de sus membresías
-- cubre al menos un día de ese mes. No cuentan las membresías canceladas (son
-- un error que se anuló) ni los pases de visita (planes.es_pase): un visitante
-- de un día no es alguien que entró al gym. Se cuenta a todos los que tienen
-- el rol de atleta, también a los inactivos: justamente son los que se fueron.
--
-- retencion_cohortes(gym, meses) da, para las cohortes de los últimos
-- `meses` meses (de 1 a 24), una fila por cohorte y por mes desde que empezó
-- hasta el mes actual: mes 0 es el de entrada. Solo el admin: es una cifra del
-- negocio. Solo cuenta; no devuelve datos de ninguna persona.

create function public.retencion_cohortes(p_gym_id uuid, p_meses int default 12)
returns table (cohorte date, mes int, atletas int, activos int)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_este_mes date := date_trunc('month', privado.hoy(p_gym_id))::date;
begin
  if not privado.tengo_rol(p_gym_id, 'admin') then
    perform privado.rechazar('sin_permiso', 'Solo el admin del gym ve la retención');
  end if;
  if p_meses is null or p_meses not between 1 and 24 then
    perform privado.rechazar('meses_invalidos', 'Los meses van de 1 a 24');
  end if;

  return query
    with membresias as (
      select m.miembro_id, m.inicio, m.fin
      from public.membresias m
      join public.miembros mi on mi.id = m.miembro_id
      left join public.planes p on p.gym_id = m.gym_id and p.id = m.plan_id
      where m.gym_id = p_gym_id
        and m.estado <> 'cancelada'
        and not coalesce(p.es_pase, false)
        and 'atleta' = any (mi.roles)
    ),
    entradas as (
      select miembro_id, date_trunc('month', min(inicio))::date as cohorte
      from membresias
      group by miembro_id
    ),
    meses as (
      select e.cohorte, e.miembro_id, k.mes, (e.cohorte + make_interval(months => k.mes))::date as desde
      from entradas e
      cross join lateral generate_series(
        0, ((extract(year from age(v_este_mes, e.cohorte)) * 12 + extract(month from age(v_este_mes, e.cohorte))))::int
      ) as k(mes)
      where e.cohorte > v_este_mes - make_interval(months => p_meses)
        and e.cohorte <= v_este_mes
    )
    select
      x.cohorte,
      x.mes,
      count(*)::int,
      count(*) filter (where exists (
        select 1 from membresias m
        where m.miembro_id = x.miembro_id
          and m.inicio <= (x.desde + interval '1 month - 1 day')::date
          and m.fin >= x.desde
      ))::int
    from meses x
    group by x.cohorte, x.mes
    order by x.cohorte, x.mes;
end;
$$;

revoke all on function public.retencion_cohortes(uuid, int) from public, anon;
grant execute on function public.retencion_cohortes(uuid, int) to authenticated;
