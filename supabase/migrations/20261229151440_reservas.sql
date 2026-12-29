-- F3-04: reservar_clase() con todas las reglas. Criterio del plan: todos los
-- casos límite pasan pruebas de pgTAP. Incluye F3-06: el bloqueo de la fila de
-- la sesión evita que dos atletas tomen el último cupo a la vez.
--
-- Reglas (plan del proyecto; decisiones del dueño del gym del 2026-12-29):
--   * La cuenta del atleta está activa y su perfil completo (F1-14).
--   * Tiene una membresía vigente el día de la clase, sin congelar ese día.
--   * El plan permite ese tipo de clase.
--   * Límite del plan: por semana (lunes a domingo) o saldo del paquete. Al
--     reservar se descuenta la clase del paquete; al cancelar a tiempo vuelve.
--   * Una clase por día, de cualquier tipo.
--   * Ventana: hasta el domingo de esta semana; desde el sábado a la hora de
--     apertura (00:00 por defecto) también toda la semana siguiente.
--   * Corte: hasta 15 minutos antes del inicio (configurable).
--   * Cupo: con la fila de la sesión bloqueada, para no sobrevender.
--   * Penalización: con un no-show sin levantar (fase 5), no reserva ese día.
--   * Un coach o el admin puede reservar a nombre del atleta, con las mismas
--     reglas aplicadas al atleta. Queda quién la hizo y, en la auditoría.
-- La hora es siempre la del servidor en la zona del gym, nunca la del celular.
--
-- Una regla que falla responde con errcode P0001 y en el hint un código para
-- la app: cuenta_no_activa, perfil_incompleto, sesion_cancelada, cerrada,
-- fuera_de_ventana, sin_plan, congelada, tipo_no_permitido, limite_semanal,
-- sin_clases, penalizado, ya_reservo_dia, ya_reservada, llena.

-- ---------------------------------------------------------------------------
-- Reglas configurables
-- ---------------------------------------------------------------------------

alter table public.gyms add constraint gyms_configuracion_reservas check (
  (not configuracion ? 'corte_reserva_min'
   or case
        when configuracion ->> 'corte_reserva_min' ~ '^[0-9]{1,3}$'
          and jsonb_typeof(configuracion -> 'corte_reserva_min') = 'number'
        then (configuracion ->> 'corte_reserva_min')::int between 0 and 120
        else false
      end)
  and
  (not configuracion ? 'apertura_semana_hora'
   or case
        when configuracion ->> 'apertura_semana_hora' ~ '^[0-9]{1,2}$'
          and jsonb_typeof(configuracion -> 'apertura_semana_hora') = 'number'
        then (configuracion ->> 'apertura_semana_hora')::int between 0 and 23
        else false
      end)
);

-- ---------------------------------------------------------------------------
-- penalizaciones: un no-show bloquea las reservas de ese día. Las crea y las
-- levanta la fase 5; aquí solo se consultan.
-- ---------------------------------------------------------------------------

create table public.penalizaciones (
  id uuid primary key default gen_random_uuid(),
  gym_id uuid not null references public.gyms (id) on delete restrict,
  miembro_id uuid not null,
  reserva_id uuid,
  fecha date not null, -- el día bloqueado
  creado_en timestamptz not null default now(),
  levantada_en timestamptz,
  levantada_por uuid,
  motivo_levantamiento text check (char_length(motivo_levantamiento) <= 300),
  unique (gym_id, id),
  foreign key (gym_id, miembro_id) references public.miembros (gym_id, id) on delete cascade,
  foreign key (gym_id, levantada_por) references public.miembros (gym_id, id) on delete set null (levantada_por)
);

create index penalizaciones_miembro_idx on public.penalizaciones (miembro_id, fecha);

alter table public.penalizaciones enable row level security;

revoke all on public.penalizaciones from anon, authenticated;
grant select on public.penalizaciones to authenticated;

create policy "atleta ve sus penalizaciones"
on public.penalizaciones for select to authenticated
using (miembro_id = (select privado.mi_miembro(gym_id)));

create policy "staff ve las penalizaciones del gym"
on public.penalizaciones for select to authenticated
using ((select privado.soy_staff(gym_id)));

-- ---------------------------------------------------------------------------
-- reservas
-- ---------------------------------------------------------------------------

create table public.reservas (
  id uuid primary key default gen_random_uuid(),
  gym_id uuid not null references public.gyms (id) on delete restrict,
  sesion_id uuid not null,
  miembro_id uuid not null,
  membresia_id uuid not null,
  fecha_local date not null, -- copia de la sesión, para "una por día"
  estado text not null default 'reservada'
    check (estado in ('reservada', 'en_espera', 'cancelada', 'asistio', 'no_show')),
  origen text not null default 'atleta' check (origen in ('atleta', 'coach', 'recurrente', 'lista_espera')),
  reservada_por uuid,
  creado_en timestamptz not null default now(),
  en_espera_desde timestamptz,
  cancelada_en timestamptz,
  cancelada_por uuid,
  -- Si se descontó una clase del paquete al reservar (para devolverla).
  desconto_clase boolean not null default false,
  checkin_en timestamptz,
  asistencia_marcada_por uuid,

  unique (gym_id, id),
  unique (sesion_id, miembro_id),
  foreign key (gym_id, sesion_id) references public.sesiones (gym_id, id) on delete cascade,
  foreign key (gym_id, miembro_id) references public.miembros (gym_id, id) on delete cascade,
  foreign key (gym_id, membresia_id) references public.membresias (gym_id, id) on delete cascade,
  foreign key (gym_id, reservada_por) references public.miembros (gym_id, id) on delete set null (reservada_por),
  foreign key (gym_id, cancelada_por) references public.miembros (gym_id, id) on delete set null (cancelada_por),
  foreign key (gym_id, asistencia_marcada_por) references public.miembros (gym_id, id) on delete set null (asistencia_marcada_por),
  check ((estado = 'cancelada') = (cancelada_en is not null))
);

-- Una clase por día: ni un error en el código ni dos solicitudes a la vez
-- crean dos reservas el mismo día.
create unique index reservas_una_por_dia on public.reservas (miembro_id, fecha_local)
  where estado in ('reservada', 'asistio', 'no_show');

create index reservas_sesion_idx on public.reservas (sesion_id, estado);
create index reservas_miembro_idx on public.reservas (miembro_id, fecha_local);

alter table public.penalizaciones
  add foreign key (gym_id, reserva_id) references public.reservas (gym_id, id) on delete set null (reserva_id);

alter table public.reservas enable row level security;

revoke all on public.reservas from anon, authenticated;
grant select on public.reservas to authenticated;

create policy "atleta ve sus reservas"
on public.reservas for select to authenticated
using (miembro_id = (select privado.mi_miembro(gym_id)));

-- El coach ve todas las del gym por ahora; "solo las de sus clases" llega con
-- es_mi_atleta (F3-09).
create policy "staff ve las reservas del gym"
on public.reservas for select to authenticated
using ((select privado.soy_staff(gym_id)));

-- Lo que cuenta como lugar ocupado y como "la clase del día".
create function privado.reserva_ocupa(p_estado text)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select p_estado in ('reservada', 'asistio', 'no_show');
$$;

revoke all on function privado.reserva_ocupa(text) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- La ventana de reserva: hasta qué día se puede reservar ahora.
-- ---------------------------------------------------------------------------

create function privado.ultimo_dia_reservable(p_gym_id uuid)
returns date
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_ahora timestamp;
  v_hoy date;
  v_domingo date;
  v_hora int := privado.regla_gym(p_gym_id, 'apertura_semana_hora', 0);
begin
  select now() at time zone g.zona_horaria into v_ahora from public.gyms g where g.id = p_gym_id;
  v_hoy := v_ahora::date;
  v_domingo := v_hoy + (7 - extract(isodow from v_hoy)::int);
  -- Desde el sábado a la hora de apertura (o el domingo), la semana siguiente.
  if extract(isodow from v_hoy) = 7
     or (extract(isodow from v_hoy) = 6 and extract(hour from v_ahora) >= v_hora) then
    return v_domingo + 7;
  end if;
  return v_domingo;
end;
$$;

revoke all on function privado.ultimo_dia_reservable(uuid) from public, anon, authenticated;

-- Un error de regla, con su código para la app.
create function privado.rechazar(p_codigo text, p_mensaje text)
returns void
language plpgsql
set search_path = ''
as $$
begin
  raise exception '%', p_mensaje using errcode = 'P0001', hint = p_codigo;
end;
$$;

revoke all on function privado.rechazar(text, text) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- reservar_clase
-- ---------------------------------------------------------------------------

create function public.reservar_clase(p_sesion_id uuid, p_miembro_id uuid default null)
returns uuid
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_sesion public.sesiones;
  v_yo uuid;
  v_atleta public.miembros;
  v_membresia public.membresias;
  v_previa public.reservas;
  v_origen text := 'atleta';
  v_corte int;
  v_ocupados int;
  v_semana int;
  v_lunes date;
  v_id uuid;
begin
  -- F3-06: la fila de la sesión queda bloqueada hasta el final de la
  -- transacción; dos reservas del último cupo se esperan una a la otra.
  select * into v_sesion from public.sesiones s where s.id = p_sesion_id for update;
  if not found then
    raise exception 'La sesión no existe' using errcode = '42501';
  end if;

  v_yo := privado.mi_miembro(v_sesion.gym_id);
  if v_yo is null then
    raise exception 'No eres miembro de este gym' using errcode = '42501';
  end if;

  -- A nombre de otro: solo coach o admin, y las reglas son las del atleta.
  if p_miembro_id is not null and p_miembro_id <> v_yo then
    if not privado.soy_staff(v_sesion.gym_id) then
      raise exception 'Solo coach o admin reservan a nombre de otro' using errcode = '42501';
    end if;
    v_origen := 'coach';
  end if;

  select * into v_atleta from public.miembros m
  where m.gym_id = v_sesion.gym_id and m.id = coalesce(p_miembro_id, v_yo);
  if not found then
    raise exception 'El atleta no es de este gym' using errcode = '42501';
  end if;

  -- La cuenta y el perfil.
  if v_atleta.estado <> 'activo' then
    perform privado.rechazar('cuenta_no_activa', 'La cuenta no está activa');
  end if;
  if cardinality(privado.faltantes_perfil(v_atleta.id)) > 0 then
    perform privado.rechazar('perfil_incompleto', 'Falta completar el perfil');
  end if;

  -- La sesión y la hora.
  if v_sesion.estado <> 'programada' then
    perform privado.rechazar('sesion_cancelada', 'La clase está cancelada');
  end if;
  v_corte := privado.regla_gym(v_sesion.gym_id, 'corte_reserva_min', 15);
  if now() > v_sesion.inicia_en - make_interval(mins => v_corte) then
    perform privado.rechazar('cerrada', 'Las reservas de esta clase ya cerraron');
  end if;
  if v_sesion.fecha_local > privado.ultimo_dia_reservable(v_sesion.gym_id) then
    perform privado.rechazar('fuera_de_ventana', 'Esa semana todavía no abre');
  end if;

  -- Ya la tenía: la misma reserva (un segundo clic no duplica).
  select * into v_previa from public.reservas r
  where r.sesion_id = v_sesion.id and r.miembro_id = v_atleta.id;
  if found and privado.reserva_ocupa(v_previa.estado) then
    perform privado.rechazar('ya_reservada', 'Ya tienes esta clase reservada');
  end if;

  -- La membresía de ese día.
  select * into v_membresia from public.membresias m
  where m.miembro_id = v_atleta.id and m.estado = 'vigente'
    and m.inicio <= v_sesion.fecha_local and m.fin >= v_sesion.fecha_local
  limit 1;
  if not found then
    perform privado.rechazar('sin_plan', 'No hay una membresía vigente para ese día');
  end if;
  if exists (
    select 1 from public.congelamientos k
    where k.membresia_id = v_membresia.id and k.anulado_en is null
      and k.inicio <= v_sesion.fecha_local and k.inicio + k.dias - 1 >= v_sesion.fecha_local
  ) then
    perform privado.rechazar('congelada', 'La membresía está congelada ese día');
  end if;
  if cardinality(v_membresia.tipos_clase_ids) > 0
     and not v_sesion.tipo_clase_id = any (v_membresia.tipos_clase_ids) then
    perform privado.rechazar('tipo_no_permitido', 'El plan no incluye este tipo de clase');
  end if;

  -- Penalización por no-show: no reserva durante ese día.
  if exists (
    select 1 from public.penalizaciones p
    where p.miembro_id = v_atleta.id and p.levantada_en is null
      and p.fecha = privado.hoy(v_sesion.gym_id)
  ) then
    perform privado.rechazar('penalizado', 'Hoy no puedes reservar por una falta sin aviso');
  end if;

  -- Una por día.
  if exists (
    select 1 from public.reservas r
    where r.miembro_id = v_atleta.id and r.fecha_local = v_sesion.fecha_local
      and privado.reserva_ocupa(r.estado)
  ) then
    perform privado.rechazar('ya_reservo_dia', 'Ya tienes una clase ese día');
  end if;

  -- Límite del plan.
  if v_membresia.tipo_limite = 'por_semana' then
    v_lunes := v_sesion.fecha_local - (extract(isodow from v_sesion.fecha_local)::int - 1);
    select count(*) into v_semana from public.reservas r
    where r.miembro_id = v_atleta.id and privado.reserva_ocupa(r.estado)
      and r.fecha_local between v_lunes and v_lunes + 6;
    if v_semana >= v_membresia.clases_por_semana then
      perform privado.rechazar('limite_semanal', 'Ya usaste las clases de tu plan esa semana');
    end if;
  elsif v_membresia.tipo_limite = 'paquete' and v_membresia.clases_restantes < 1 then
    perform privado.rechazar('sin_clases', 'No te quedan clases en el paquete');
  end if;

  -- Cupo, con la sesión bloqueada.
  select count(*) into v_ocupados from public.reservas r
  where r.sesion_id = v_sesion.id and privado.reserva_ocupa(r.estado);
  if v_ocupados >= v_sesion.cupo then
    perform privado.rechazar('llena', 'La clase está llena');
  end if;

  -- Reservar (o volver a reservar una que se había cancelado).
  if v_previa.id is not null then
    update public.reservas
    set estado = 'reservada', membresia_id = v_membresia.id, origen = v_origen, reservada_por = v_yo,
        creado_en = now(), cancelada_en = null, cancelada_por = null,
        desconto_clase = v_membresia.tipo_limite = 'paquete'
    where id = v_previa.id
    returning id into v_id;
  else
    insert into public.reservas (
      gym_id, sesion_id, miembro_id, membresia_id, fecha_local, origen, reservada_por, desconto_clase
    )
    values (
      v_sesion.gym_id, v_sesion.id, v_atleta.id, v_membresia.id, v_sesion.fecha_local, v_origen, v_yo,
      v_membresia.tipo_limite = 'paquete'
    )
    returning id into v_id;
  end if;

  if v_membresia.tipo_limite = 'paquete' then
    update public.membresias set clases_restantes = clases_restantes - 1 where id = v_membresia.id;
  end if;

  if v_origen <> 'atleta' then
    perform privado.auditar(v_sesion.gym_id, 'reservar_a_nombre', 'reservas', v_id, null,
      jsonb_build_object('sesion_id', v_sesion.id, 'miembro_id', v_atleta.id));
  end if;

  return v_id;
end;
$$;

revoke all on function public.reservar_clase(uuid, uuid) from public, anon;
grant execute on function public.reservar_clase(uuid, uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Cancelar las reservas de una sesión cancelada (F3-03): se liberan y la clase
-- vuelve al paquete. El aviso a los atletas llega en la fase 6.
-- ---------------------------------------------------------------------------

create function privado.liberar_reservas(p_sesion_id uuid)
returns int
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_liberadas int;
begin
  with liberadas as (
    update public.reservas r
    set estado = 'cancelada', cancelada_en = now(), cancelada_por = privado.mi_miembro(r.gym_id)
    where r.sesion_id = p_sesion_id and r.estado in ('reservada', 'en_espera')
    returning r.membresia_id, r.desconto_clase
  ),
  devueltas as (
    update public.membresias m
    set clases_restantes = m.clases_restantes + x.n
    from (select membresia_id, count(*) as n from liberadas where desconto_clase group by membresia_id) x
    where m.id = x.membresia_id
    returning 1
  )
  select count(*) into v_liberadas from liberadas;
  return v_liberadas;
end;
$$;

revoke all on function privado.liberar_reservas(uuid) from public, anon, authenticated;

create or replace function privado.cancelar_sesion(p_sesion_id uuid, p_motivo text, p_feriado_id uuid default null)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
begin
  update public.sesiones
  set estado = 'cancelada',
      motivo_cancelacion = p_motivo,
      cancelada_en = now(),
      cancelada_por = privado.mi_miembro(gym_id),
      modificada = true,
      feriado_id = p_feriado_id
  where id = p_sesion_id
    and estado = 'programada';

  if found then
    perform privado.liberar_reservas(p_sesion_id);
    -- Fase 6: aquí se avisa a esos atletas.
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- Cambiar la plantilla ya no borra una sesión con reservas: la actualiza en su
-- lugar (así la generación no crea otra esa fecha), o la cancela y libera sus
-- reservas si ya no está en el horario.
-- ---------------------------------------------------------------------------

create or replace function privado.sincronizar_plantilla()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_zona text;
  v_sesion public.sesiones;
  v_sigue boolean;
begin
  if tg_op = 'UPDATE' then
    select g.zona_horaria into v_zona from public.gyms g where g.id = new.gym_id;

    for v_sesion in
      select * from public.sesiones s
      where s.plantilla_id = new.id and s.inicia_en > now() and not s.modificada
      for update
    loop
      v_sigue := new.activa
        and new.dia_semana = extract(isodow from v_sesion.fecha_local)
        and new.vigente_desde <= v_sesion.fecha_local
        and (new.vigente_hasta is null or new.vigente_hasta >= v_sesion.fecha_local);

      if not exists (
        select 1 from public.reservas r where r.sesion_id = v_sesion.id and privado.reserva_ocupa(r.estado)
      ) then
        delete from public.sesiones where id = v_sesion.id;
      elsif v_sigue then
        update public.sesiones
        set inicia_en = (v_sesion.fecha_local + new.hora_inicio) at time zone v_zona,
            termina_en = (v_sesion.fecha_local + new.hora_inicio + make_interval(mins => new.duracion_min))
                         at time zone v_zona,
            tipo_clase_id = new.tipo_clase_id,
            coach_id = new.coach_id,
            cupo = new.cupo
        where id = v_sesion.id;
      else
        perform privado.cancelar_sesion(v_sesion.id, 'La clase salió del horario');
      end if;
    end loop;

    perform privado.generar_sesiones(new.gym_id, new.id, now());
  else
    perform privado.generar_sesiones(new.gym_id, new.id);
  end if;
  return null;
end;
$$;

-- ---------------------------------------------------------------------------
-- modificar_sesion (F3-03): el cupo no baja de las reservas que ya tiene.
-- ---------------------------------------------------------------------------

create or replace function public.modificar_sesion(
  p_sesion_id uuid,
  p_hora time,
  p_duracion_min int,
  p_tipo_clase_id uuid,
  p_cupo int,
  p_coach_id uuid default null
)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_antes public.sesiones;
  v_despues public.sesiones;
  v_inicio timestamptz;
begin
  v_antes := privado.sesion_para_cambiar(p_sesion_id, true);
  if v_antes.estado <> 'programada' then
    raise exception 'La sesión está cancelada' using errcode = '22023';
  end if;
  if p_duracion_min not between 15 and 240 or p_cupo not between 1 and 100 then
    raise exception 'Duración o cupo fuera de rango' using errcode = '22023';
  end if;
  if p_cupo < (select count(*) from public.reservas r where r.sesion_id = p_sesion_id and privado.reserva_ocupa(r.estado)) then
    raise exception 'El cupo no puede ser menor que las reservas que ya tiene' using errcode = '22023';
  end if;
  perform privado.revisar_coach(v_antes.gym_id, p_coach_id);
  if p_tipo_clase_id is distinct from v_antes.tipo_clase_id and not exists (
    select 1 from public.tipos_clase t
    where t.gym_id = v_antes.gym_id and t.id = p_tipo_clase_id and t.activo
  ) then
    raise exception 'El tipo de clase no está disponible' using errcode = '22023';
  end if;

  select (v_antes.fecha_local + p_hora) at time zone g.zona_horaria into v_inicio
  from public.gyms g where g.id = v_antes.gym_id;
  if v_inicio <= now() then
    raise exception 'La nueva hora ya pasó' using errcode = '22023';
  end if;

  update public.sesiones
  set inicia_en = v_inicio,
      termina_en = v_inicio + make_interval(mins => p_duracion_min),
      tipo_clase_id = p_tipo_clase_id,
      coach_id = p_coach_id,
      cupo = p_cupo,
      modificada = true
  where id = p_sesion_id
  returning * into v_despues;

  perform privado.auditar(v_antes.gym_id, 'modificar_sesion', 'sesiones', p_sesion_id,
    to_jsonb(v_antes), to_jsonb(v_despues));
end;
$$;

-- ---------------------------------------------------------------------------
-- Para la app: los lugares que quedan en cada sesión de un rango de fechas.
-- ---------------------------------------------------------------------------

create function public.cupos_sesiones(p_gym_id uuid, p_desde date, p_hasta date)
returns table (sesion_id uuid, ocupados int, mia boolean)
language sql
stable
security definer
set search_path = ''
as $$
  select s.id,
         (select count(*)::int from public.reservas r where r.sesion_id = s.id and privado.reserva_ocupa(r.estado)),
         exists (select 1 from public.reservas r
                 where r.sesion_id = s.id and r.miembro_id = privado.mi_miembro(p_gym_id)
                   and privado.reserva_ocupa(r.estado))
  from public.sesiones s
  where s.gym_id = p_gym_id
    and privado.mi_miembro(p_gym_id) is not null
    and s.fecha_local between p_desde and least(p_hasta, p_desde + 31);
$$;

revoke all on function public.cupos_sesiones(uuid, date, date) from public, anon;
grant execute on function public.cupos_sesiones(uuid, date, date) to authenticated;
