-- F3-08: cupos en vivo. Criterio del plan: el cupo cambia en pantalla sin
-- recargar.
--
-- Realtime de tablas (postgres_changes) respeta RLS: el atleta solo recibiría
-- los cambios de sus propias reservas, no los de los demás. Por eso la base
-- avisa por un canal privado del gym (broadcast), "cupos:<gym_id>", con solo el
-- id de la sesión que cambió: nada de quién reservó. Al recibirlo, la app vuelve
-- a pedir cupos_sesiones(), que sigue siendo la que decide qué se ve.
--
-- El aviso sale con realtime.send(), que guarda el mensaje en
-- realtime.messages: si la transacción se deshace, el aviso no sale. Si
-- Realtime falla, realtime.send() solo deja una advertencia y la reserva sigue.

create function privado.avisar_cupos()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_gym uuid;
  v_sesion uuid;
begin
  if tg_table_name = 'sesiones' then
    v_gym := new.gym_id;
    v_sesion := new.id;
  elsif tg_op = 'DELETE' then
    v_gym := old.gym_id;
    v_sesion := old.sesion_id;
  else
    v_gym := new.gym_id;
    v_sesion := new.sesion_id;
  end if;

  perform realtime.send(jsonb_build_object('sesion_id', v_sesion), 'cupos', 'cupos:' || v_gym, true);
  return null;
end;
$$;

revoke all on function privado.avisar_cupos() from public, anon, authenticated;

-- Cambia el número de lugares ocupados: una reserva nueva, una cancelada, o una
-- que pasa de lista de espera a reservada.
create trigger avisar_cupos
after insert or delete or update of estado on public.reservas
for each row execute function privado.avisar_cupos();

-- Cambia lo que se muestra de la sesión: cancelada, reactivada, otro cupo u
-- otra hora.
create trigger avisar_cupos
after update of estado, cupo, inicia_en, termina_en, tipo_clase_id on public.sesiones
for each row
when (old.estado is distinct from new.estado or old.cupo is distinct from new.cupo
      or old.inicia_en is distinct from new.inicia_en or old.termina_en is distinct from new.termina_en
      or old.tipo_clase_id is distinct from new.tipo_clase_id)
execute function privado.avisar_cupos();

-- Quién escucha el canal: los miembros del gym (también con la cuenta
-- pendiente, como el horario). Nadie publica en él desde la app: no hay
-- política de insert.
create function privado.puedo_oir_canal(p_topic text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select p_topic ~ '^cupos:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
     and privado.mi_miembro(substr(p_topic, 7)::uuid) is not null;
$$;

revoke all on function privado.puedo_oir_canal(text) from public, anon;
grant execute on function privado.puedo_oir_canal(text) to authenticated;

create policy "miembros oyen los cupos de su gym"
on realtime.messages for select to authenticated
using (
  realtime.messages.extension = 'broadcast'
  and (select privado.puedo_oir_canal(realtime.topic()))
);
