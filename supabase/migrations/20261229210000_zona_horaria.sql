-- F3-10: reglas de horario con la zona del gym, validadas en el servidor.
-- Criterio del plan: cambiar el reloj del celular no permite reservar fuera de
-- tiempo.
--
-- Las reglas ya usan la hora del servidor (now()) y la zona del gym, nunca la
-- del celular: reservar_clase y cancelar_reserva no reciben ninguna hora. Aquí
-- solo cambia que ultimo_dia_reservable acepta el instante a evaluar (por
-- defecto, ahora), para probar la apertura del sábado minuto a minuto. No se
-- expone a la app: sigue en el esquema privado y sin permiso para nadie.

drop function privado.ultimo_dia_reservable(uuid);

create function privado.ultimo_dia_reservable(p_gym_id uuid, p_ahora timestamptz default now())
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
  -- La hora del reloj en el gym (sin zona), para saber qué día y hora es allá.
  select p_ahora at time zone g.zona_horaria into v_ahora from public.gyms g where g.id = p_gym_id;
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

revoke all on function privado.ultimo_dia_reservable(uuid, timestamptz) from public, anon, authenticated;
