-- F6-11: invitados a una clase de prueba. Decisión del dueño del gym
-- (2026-12-30): no hay formulario público. El interesado escribe por WhatsApp,
-- y el coach o el admin lo agrega como invitado a la clase que escogió. Así no
-- hace falta Turnstile ni abrir nada a anon.
--
-- Un invitado no es miembro del gym: solo nombre, teléfono y una nota. Ocupa
-- un lugar del cupo, como una reserva; el staff le pasa lista (vino o no vino)
-- y lo puede quitar, y el lugar vuelve a quedar libre (sube la lista de
-- espera). Un invitado que no vino no tiene penalización.
--
-- El cupo ahora lo cuenta privado.ocupados(sesion): reservas que ocupan más
-- invitados no quitados. Lo usan validar_reserva, unirse_lista_espera,
-- promover_lista y cupos_sesiones, que se copian aquí igual que en su última
-- versión, cambiando solo ese conteo.
--
-- Acceso (docs/reglas-de-acceso.md): solo el staff del gym ve a los invitados;
-- nadie escribe la tabla directo, solo con las funciones, que se auditan.

create table public.invitados (
  id uuid primary key default gen_random_uuid(),
  gym_id uuid not null references public.gyms (id) on delete restrict,
  sesion_id uuid not null,
  nombre text not null check (char_length(trim(nombre)) between 2 and 80),
  telefono text not null default '' check (char_length(telefono) <= 30),
  nota text not null default '' check (char_length(nota) <= 200),
  estado text not null default 'reservado' check (estado in ('reservado', 'asistio', 'no_vino', 'quitado')),
  agregado_por uuid,
  marcado_por uuid,
  quitado_en timestamptz,
  creado_en timestamptz not null default now(),

  unique (gym_id, id),
  foreign key (gym_id, sesion_id) references public.sesiones (gym_id, id) on delete cascade,
  foreign key (gym_id, agregado_por) references public.miembros (gym_id, id) on delete set null (agregado_por),
  foreign key (gym_id, marcado_por) references public.miembros (gym_id, id) on delete set null (marcado_por),
  check ((estado = 'quitado') = (quitado_en is not null))
);

create index invitados_sesion_idx on public.invitados (sesion_id, estado);
create index invitados_gym_idx on public.invitados (gym_id, creado_en desc);

alter table public.invitados enable row level security;
revoke all on public.invitados from public, anon, authenticated;
grant select on public.invitados to authenticated;

create policy "el staff ve a los invitados de su gym"
on public.invitados for select to authenticated
using ((select privado.soy_staff(gym_id)));

-- Los invitados también cambian el cupo que se ve en vivo (F3-08).
create trigger avisar_cupos
after insert or delete or update of estado on public.invitados
for each row execute function privado.avisar_cupos();

-- Lugares ocupados de una sesión: reservas que ocupan e invitados no quitados.
create function privado.ocupados(p_sesion_id uuid)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select (select count(*) from public.reservas r where r.sesion_id = p_sesion_id and privado.reserva_ocupa(r.estado))::int
       + (select count(*) from public.invitados i where i.sesion_id = p_sesion_id and i.estado <> 'quitado')::int;
$$;

revoke all on function privado.ocupados(uuid) from public, anon, authenticated;

-- privado.validar_reserva: igual que en 20261229320000_promocion_lista_espera.sql, con el cupo de privado.ocupados().
create or replace function privado.validar_reserva(p_sesion public.sesiones, p_atleta public.miembros, p_revisar_cupo boolean)
returns public.membresias
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_membresia public.membresias;
  v_previa public.reservas;
  v_semana int;
  v_lunes date;
  v_ocupados int;
begin
  -- La cuenta y el perfil.
  if p_atleta.estado <> 'activo' then
    perform privado.rechazar('cuenta_no_activa', 'La cuenta no está activa');
  end if;
  if cardinality(privado.faltantes_perfil(p_atleta.id)) > 0 then
    perform privado.rechazar('perfil_incompleto', 'Falta completar el perfil');
  end if;

  -- La sesión y la hora.
  if p_sesion.estado <> 'programada' then
    perform privado.rechazar('sesion_cancelada', 'La clase está cancelada');
  end if;
  if now() > p_sesion.inicia_en - make_interval(mins => privado.regla_gym(p_sesion.gym_id, 'corte_reserva_min', 15)) then
    perform privado.rechazar('cerrada', 'Las reservas de esta clase ya cerraron');
  end if;
  if p_sesion.fecha_local > privado.ultimo_dia_reservable(p_sesion.gym_id) then
    perform privado.rechazar('fuera_de_ventana', 'Esa semana todavía no abre');
  end if;

  -- Ya la tenía.
  select * into v_previa from public.reservas r
  where r.sesion_id = p_sesion.id and r.miembro_id = p_atleta.id;
  if found and privado.reserva_ocupa(v_previa.estado) then
    perform privado.rechazar('ya_reservada', 'Ya tienes esta clase reservada');
  end if;

  -- La membresía de ese día (el staff entrena sin plan).
  if not p_atleta.roles && array['coach', 'admin'] then
    select * into v_membresia from public.membresias m
    where m.miembro_id = p_atleta.id and m.estado = 'vigente'
      and m.inicio <= p_sesion.fecha_local and m.fin >= p_sesion.fecha_local
    limit 1;
    if not found then
      perform privado.rechazar('sin_plan', 'No hay una membresía vigente para ese día');
    end if;
    if exists (
      select 1 from public.congelamientos k
      where k.membresia_id = v_membresia.id and k.anulado_en is null
        and k.inicio <= p_sesion.fecha_local and k.inicio + k.dias - 1 >= p_sesion.fecha_local
    ) then
      perform privado.rechazar('congelada', 'La membresía está congelada ese día');
    end if;
    if cardinality(v_membresia.tipos_clase_ids) > 0
       and not p_sesion.tipo_clase_id = any (v_membresia.tipos_clase_ids) then
      perform privado.rechazar('tipo_no_permitido', 'El plan no incluye este tipo de clase');
    end if;
  end if;

  -- Penalización por no-show: no reserva durante ese día.
  if exists (
    select 1 from public.penalizaciones p
    where p.miembro_id = p_atleta.id and p.levantada_en is null
      and p.fecha = privado.hoy(p_sesion.gym_id)
  ) then
    perform privado.rechazar('penalizado', 'Hoy no puedes reservar por una falta sin aviso');
  end if;

  -- Una por día.
  if exists (
    select 1 from public.reservas r
    where r.miembro_id = p_atleta.id and r.fecha_local = p_sesion.fecha_local
      and privado.reserva_ocupa(r.estado)
  ) then
    perform privado.rechazar('ya_reservo_dia', 'Ya tienes una clase ese día');
  end if;

  -- Límite del plan.
  if v_membresia.tipo_limite = 'por_semana' then
    v_lunes := p_sesion.fecha_local - (extract(isodow from p_sesion.fecha_local)::int - 1);
    select count(*) into v_semana from public.reservas r
    where r.miembro_id = p_atleta.id and privado.reserva_ocupa(r.estado)
      and r.fecha_local between v_lunes and v_lunes + 6;
    if v_semana >= v_membresia.clases_por_semana then
      perform privado.rechazar('limite_semanal', 'Ya usaste las clases de tu plan esa semana');
    end if;
  elsif v_membresia.tipo_limite = 'paquete' and v_membresia.clases_restantes < 1 then
    perform privado.rechazar('sin_clases', 'No te quedan clases en el paquete');
  end if;

  -- Cupo (quien llama ya bloqueó la sesión).
  if p_revisar_cupo then
    v_ocupados := privado.ocupados(p_sesion.id);
    if v_ocupados >= p_sesion.cupo then
      perform privado.rechazar('llena', 'La clase está llena');
    end if;
  end if;

  return v_membresia;
end;
$$;

-- public.unirse_lista_espera: igual que en 20261229330000_promocion_idempotente.sql, con el cupo de privado.ocupados().
create or replace function public.unirse_lista_espera(p_sesion_id uuid)
returns uuid
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_sesion public.sesiones;
  v_atleta public.miembros;
  v_membresia public.membresias;
  v_previa public.reservas;
  v_ocupados int;
  v_id uuid;
begin
  -- Mismo orden de bloqueo que reservar_clase: primero la sesión.
  select * into v_sesion from public.sesiones s where s.id = p_sesion_id for update;
  if not found then
    raise exception 'La sesión no existe' using errcode = '42501';
  end if;
  select * into v_atleta from public.miembros m
  where m.gym_id = v_sesion.gym_id and m.id = privado.mi_miembro(v_sesion.gym_id);
  if not found then
    raise exception 'No eres miembro de este gym' using errcode = '42501';
  end if;

  perform privado.bloquear_atleta(v_atleta.id);

  select * into v_previa from public.reservas r
  where r.sesion_id = v_sesion.id and r.miembro_id = v_atleta.id;
  if found and v_previa.estado = 'en_espera' then
    return v_previa.id; -- ya estaba: un segundo clic no hace nada
  end if;

  v_membresia := privado.validar_reserva(v_sesion, v_atleta, false);

  -- Solo con la clase llena: si hay lugar, se reserva.
  v_ocupados := privado.ocupados(v_sesion.id);
  if v_ocupados < v_sesion.cupo then
    perform privado.rechazar('hay_cupo', 'Todavía hay lugar: reserva la clase');
  end if;

  -- La hora real de llegada (no la de la transacción) da el orden de la fila.
  if v_previa.id is not null then
    update public.reservas
    set estado = 'en_espera', en_espera_desde = clock_timestamp(), membresia_id = v_membresia.id, origen = 'atleta',
        reservada_por = v_atleta.id, creado_en = now(), cancelada_en = null, cancelada_por = null,
        desconto_clase = false
    where id = v_previa.id
    returning id into v_id;
  else
    insert into public.reservas (
      gym_id, sesion_id, miembro_id, membresia_id, fecha_local, estado, en_espera_desde, origen, reservada_por
    )
    values (
      v_sesion.gym_id, v_sesion.id, v_atleta.id, v_membresia.id, v_sesion.fecha_local, 'en_espera', clock_timestamp(),
      'atleta', v_atleta.id
    )
    returning id into v_id;
  end if;

  return v_id;
end;
$$;

-- privado.promover_lista: igual que en 20261229330000_promocion_idempotente.sql, con el cupo de privado.ocupados().
create or replace function privado.promover_lista(p_sesion_id uuid)
returns int
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_sesion public.sesiones;
  v_espera public.reservas;
  v_atleta public.miembros;
  v_membresia public.membresias;
  v_ocupados int;
  v_promovidos int := 0;
begin
  select * into v_sesion from public.sesiones where id = p_sesion_id for update;
  if not found or v_sesion.estado <> 'programada'
     or now() > v_sesion.inicia_en - make_interval(mins => privado.regla_gym(v_sesion.gym_id, 'corte_reserva_min', 15)) then
    return 0;
  end if;

  -- La fila se lee sin bloquearla: la sesión ya está bloqueada, y cada
  -- candidato se vuelve a leer después de tomar su candado de atleta.
  for v_espera in
    select * from public.reservas r
    where r.sesion_id = p_sesion_id and r.estado = 'en_espera'
    order by r.en_espera_desde, r.id
  loop
    v_ocupados := privado.ocupados(p_sesion_id);
    exit when v_ocupados >= v_sesion.cupo;

    -- F5-10: si otra operación lo tiene (otra clase lo promueve o él está
    -- reservando), se salta. Si no, se revisa otra vez que siga en la fila.
    if not privado.intentar_bloquear_atleta(v_espera.miembro_id) then
      continue;
    end if;
    perform 1 from public.reservas r where r.id = v_espera.id and r.estado = 'en_espera' for update;
    if not found then
      continue; -- ya salió de la fila (reservó otra clase ese día)
    end if;

    select * into v_atleta from public.miembros where id = v_espera.miembro_id;
    begin
      v_membresia := privado.validar_reserva(v_sesion, v_atleta, true);
      update public.reservas
      set estado = 'reservada', origen = 'lista_espera', reservada_por = null, membresia_id = v_membresia.id,
          creado_en = now(), desconto_clase = coalesce(v_membresia.tipo_limite = 'paquete', false)
      where id = v_espera.id;
    exception
      when sqlstate 'P0001' then
        continue; -- ya no puede reservar: se salta y sigue en la fila
      when unique_violation then
        continue; -- red de seguridad: ya tiene otra clase ese día
    end;
    if v_membresia.tipo_limite = 'paquete' then
      update public.membresias set clases_restantes = clases_restantes - 1 where id = v_membresia.id;
    end if;
    perform privado.salir_de_listas_del_dia(v_espera.id, null);

    perform privado.auditar(v_sesion.gym_id, 'promover_lista_espera', 'reservas', v_espera.id,
      jsonb_build_object('estado', 'en_espera'), jsonb_build_object('estado', 'reservada'));
    v_promovidos := v_promovidos + 1;
  end loop;

  return v_promovidos;
end;
$$;

-- public.cupos_sesiones: igual que en 20261229151440_reservas.sql, con el cupo de privado.ocupados().
create or replace function public.cupos_sesiones(p_gym_id uuid, p_desde date, p_hasta date)
returns table (sesion_id uuid, ocupados int, mia boolean)
language sql
stable
security definer
set search_path = ''
as $$
  select s.id,
         privado.ocupados(s.id),
         exists (select 1 from public.reservas r
                 where r.sesion_id = s.id and r.miembro_id = privado.mi_miembro(p_gym_id)
                   and privado.reserva_ocupa(r.estado))
  from public.sesiones s
  where s.gym_id = p_gym_id
    and privado.mi_miembro(p_gym_id) is not null
    and s.fecha_local between p_desde and least(p_hasta, p_desde + 31);
$$;

-- El staff agrega un invitado a una clase que no ha terminado, si hay lugar.
create function public.agregar_invitado(p_sesion_id uuid, p_nombre text, p_telefono text default '', p_nota text default '')
returns uuid
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_sesion public.sesiones;
  v_id uuid;
begin
  select * into v_sesion from public.sesiones s where s.id = p_sesion_id for update;
  if v_sesion.id is null or not privado.soy_staff(v_sesion.gym_id) then
    perform privado.rechazar('sin_permiso', 'Solo el staff del gym agrega invitados');
  end if;
  if v_sesion.estado <> 'programada' then
    perform privado.rechazar('sesion_cancelada', 'La clase está cancelada');
  end if;
  if now() > v_sesion.termina_en then
    perform privado.rechazar('ya_paso', 'La clase ya terminó');
  end if;
  if privado.ocupados(v_sesion.id) >= v_sesion.cupo then
    perform privado.rechazar('llena', 'La clase está llena');
  end if;

  insert into public.invitados (gym_id, sesion_id, nombre, telefono, nota, agregado_por)
  values (v_sesion.gym_id, v_sesion.id, trim(p_nombre), trim(coalesce(p_telefono, '')), trim(coalesce(p_nota, '')),
          privado.mi_miembro(v_sesion.gym_id))
  returning id into v_id;

  perform privado.auditar(v_sesion.gym_id, 'agregar_invitado', 'invitados', v_id, null,
    jsonb_build_object('sesion_id', v_sesion.id, 'nombre', trim(p_nombre)));
  return v_id;
end;
$$;

-- El staff quita a un invitado antes de que termine la clase: el lugar queda
-- libre y sube el primero de la lista de espera, si todavía se puede.
create function public.quitar_invitado(p_invitado_id uuid)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_invitado public.invitados;
  v_sesion public.sesiones;
begin
  select * into v_invitado from public.invitados where id = p_invitado_id;
  if v_invitado.id is null or not privado.soy_staff(v_invitado.gym_id) then
    perform privado.rechazar('sin_permiso', 'Solo el staff del gym quita invitados');
  end if;
  -- El mismo orden de candados que las reservas: primero la sesión.
  select * into v_sesion from public.sesiones where id = v_invitado.sesion_id for update;
  select * into v_invitado from public.invitados where id = p_invitado_id for update;
  if v_invitado.estado = 'quitado' then
    return; -- ya estaba
  end if;
  if now() > v_sesion.termina_en then
    perform privado.rechazar('ya_paso', 'La clase ya terminó');
  end if;

  update public.invitados set estado = 'quitado', quitado_en = now() where id = p_invitado_id;
  perform privado.auditar(v_invitado.gym_id, 'quitar_invitado', 'invitados', v_invitado.id,
    jsonb_build_object('estado', v_invitado.estado), jsonb_build_object('estado', 'quitado'));
  perform privado.promover_lista(v_sesion.id);
end;
$$;

-- El pase de lista del invitado: la misma ventana que marcar_asistencia (F5-01).
-- No penaliza a nadie.
create function public.marcar_invitado(p_invitado_id uuid, p_vino boolean)
returns text
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_invitado public.invitados;
  v_sesion public.sesiones;
  v_nuevo text := case when p_vino then 'asistio' else 'no_vino' end;
begin
  select * into v_invitado from public.invitados where id = p_invitado_id for update;
  if v_invitado.id is null or not privado.soy_staff(v_invitado.gym_id) then
    perform privado.rechazar('sin_permiso', 'Solo el staff del gym pasa lista');
  end if;
  if v_invitado.estado = 'quitado' then
    perform privado.rechazar('no_marcable', 'Este invitado no está en la clase');
  end if;
  select * into v_sesion from public.sesiones where id = v_invitado.sesion_id;
  if v_sesion.estado = 'cancelada' then
    perform privado.rechazar('sesion_cancelada', 'La clase está cancelada');
  end if;
  if now() < v_sesion.inicia_en - interval '15 minutes' then
    perform privado.rechazar('muy_pronto', 'La lista se pasa desde 15 minutos antes de la clase');
  end if;
  if now() > v_sesion.inicia_en + interval '2 days' then
    perform privado.rechazar('muy_tarde', 'Ya pasaron más de 2 días desde la clase');
  end if;
  if v_invitado.estado = v_nuevo then
    return v_nuevo;
  end if;

  update public.invitados set estado = v_nuevo, marcado_por = privado.mi_miembro(v_invitado.gym_id)
  where id = p_invitado_id;
  perform privado.auditar(v_invitado.gym_id, 'marcar_invitado', 'invitados', v_invitado.id,
    jsonb_build_object('estado', v_invitado.estado), jsonb_build_object('estado', v_nuevo));
  return v_nuevo;
end;
$$;

revoke all on function public.agregar_invitado(uuid, text, text, text) from public, anon;
revoke all on function public.quitar_invitado(uuid) from public, anon;
revoke all on function public.marcar_invitado(uuid, boolean) from public, anon;
grant execute on function public.agregar_invitado(uuid, text, text, text) to authenticated;
grant execute on function public.quitar_invitado(uuid) to authenticated;
grant execute on function public.marcar_invitado(uuid, boolean) to authenticated;
