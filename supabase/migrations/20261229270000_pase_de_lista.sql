-- F5-01 y F5-03: pase de lista y penalización por no-show.
--
-- F5-01 (criterio del plan: la asistencia queda registrada por sesión): el
-- coach o el admin marca cada reserva como asistió o no asistió con
-- marcar_asistencia(). Se puede desde 15 minutos antes de la clase (cuando
-- llegan los atletas) hasta 2 días después de que empezó, para corregir.
-- Cambiar la marca queda en la auditoría.
--
-- F5-03 (criterio: un intento de reserva ese día se rechaza con un mensaje
-- claro): un no-show crea una penalización para el día de la clase, y
-- reservar_clase() (F3-04) ya rechaza con 'penalizado' mientras dure. Si la
-- marca se corrige (no-show → asistió), la penalización se borra, salvo que
-- un admin ya la hubiera levantado (F5-04), que queda en el historial.
--
-- La penalización la pone un trigger en reservas, así vale igual para el
-- no-show automático (F5-02).

create function public.marcar_asistencia(p_reserva_id uuid, p_asistio boolean)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_reserva public.reservas;
  v_sesion public.sesiones;
  v_nuevo text := case when p_asistio then 'asistio' else 'no_show' end;
begin
  select * into v_reserva from public.reservas where id = p_reserva_id for update;
  if v_reserva.id is null or not privado.soy_staff(v_reserva.gym_id) then
    perform privado.rechazar('sin_permiso', 'Solo el staff del gym pasa lista');
  end if;
  if v_reserva.estado not in ('reservada', 'asistio', 'no_show') then
    perform privado.rechazar('no_marcable', 'Esta reserva no está en la clase');
  end if;

  select * into v_sesion from public.sesiones where id = v_reserva.sesion_id;
  if v_sesion.estado = 'cancelada' then
    perform privado.rechazar('sesion_cancelada', 'La clase está cancelada');
  end if;
  if now() < v_sesion.inicia_en - interval '15 minutes' then
    perform privado.rechazar('muy_pronto', 'La lista se pasa desde 15 minutos antes de la clase');
  end if;
  if now() > v_sesion.inicia_en + interval '2 days' then
    perform privado.rechazar('muy_tarde', 'Ya pasaron más de 2 días desde la clase');
  end if;

  if v_reserva.estado = v_nuevo then
    return v_nuevo; -- ya estaba así
  end if;

  update public.reservas
  set estado = v_nuevo, asistencia_marcada_por = privado.mi_miembro(v_reserva.gym_id)
  where id = p_reserva_id;

  -- Corregir una marca ya puesta queda en la auditoría.
  if v_reserva.estado <> 'reservada' then
    perform privado.auditar(v_reserva.gym_id, 'corregir_asistencia', 'reservas', v_reserva.id,
      jsonb_build_object('estado', v_reserva.estado), jsonb_build_object('estado', v_nuevo));
  end if;

  return v_nuevo;
end;
$$;

revoke all on function public.marcar_asistencia(uuid, boolean) from public, anon;
grant execute on function public.marcar_asistencia(uuid, boolean) to authenticated;

-- F5-03: un no-show penaliza el día de la clase; corregirlo quita la penalización.
create function privado.penalizar_no_show()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.estado = 'no_show' and old.estado <> 'no_show' then
    insert into public.penalizaciones (gym_id, miembro_id, reserva_id, fecha)
    select new.gym_id, new.miembro_id, new.id, new.fecha_local
    where not exists (select 1 from public.penalizaciones p where p.reserva_id = new.id);
  elsif old.estado = 'no_show' and new.estado <> 'no_show' then
    delete from public.penalizaciones where reserva_id = new.id and levantada_en is null;
  end if;
  return null;
end;
$$;

revoke all on function privado.penalizar_no_show() from public, anon, authenticated;

create trigger reservas_penalizar_no_show
after update of estado on public.reservas
for each row execute function privado.penalizar_no_show();

create unique index penalizaciones_una_por_reserva on public.penalizaciones (reserva_id) where reserva_id is not null;
