-- F6-08: anuncios del gym al abrir la app (cierres, feriados, cambios de
-- horario). Criterio del plan: el admin publica un aviso visible para todos.
--
-- Un anuncio tiene título, un mensaje opcional y, si se quiere, un último día
-- visible (en la hora del gym). Sin ese día, se ve hasta que el admin lo quite.
--
-- Acceso (docs/reglas-de-acceso.md): los miembros del gym (también con la
-- cuenta pendiente) leen los anuncios vigentes; el admin lee también los ya
-- vencidos y los publica y los quita solo con funciones, que dejan auditoría.

create table public.anuncios (
  id uuid primary key default gen_random_uuid(),
  gym_id uuid not null references public.gyms (id) on delete restrict,
  titulo text not null check (char_length(trim(titulo)) between 2 and 80),
  mensaje text not null default '' check (char_length(mensaje) <= 500),
  -- Último día que se ve, en la hora del gym; null = hasta que se quite.
  hasta date,
  creado_por uuid,
  creado_en timestamptz not null default now(),
  unique (gym_id, id),
  foreign key (gym_id, creado_por) references public.miembros (gym_id, id) on delete set null (creado_por)
);

create index anuncios_gym_creado on public.anuncios (gym_id, creado_en desc);

alter table public.anuncios enable row level security;

revoke all on public.anuncios from anon, authenticated;
grant select on public.anuncios to authenticated;

create policy "miembros ven los anuncios vigentes; el admin, todos"
on public.anuncios for select to authenticated
using (
  (select privado.tengo_rol(gym_id, 'admin'))
  or ((select privado.mi_miembro(gym_id)) is not null and (hasta is null or hasta >= privado.hoy(gym_id)))
);

create function public.publicar_anuncio(p_gym_id uuid, p_titulo text, p_mensaje text, p_hasta date default null)
returns uuid
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_id uuid;
  v_titulo text := trim(p_titulo);
  v_mensaje text := trim(coalesce(p_mensaje, ''));
begin
  if not privado.tengo_rol(p_gym_id, 'admin') then
    perform privado.rechazar('sin_permiso', 'Solo el admin del gym publica anuncios');
  end if;
  if p_hasta is not null and p_hasta < privado.hoy(p_gym_id) then
    perform privado.rechazar('fecha_invalida', 'El último día no puede ser antes de hoy');
  end if;

  insert into public.anuncios (gym_id, titulo, mensaje, hasta, creado_por)
  values (p_gym_id, v_titulo, v_mensaje, p_hasta, privado.mi_miembro(p_gym_id))
  returning id into v_id;

  perform privado.auditar(p_gym_id, 'publicar_anuncio', 'anuncios', v_id, null,
    jsonb_build_object('titulo', v_titulo, 'hasta', p_hasta));
  return v_id;
end;
$$;

create function public.quitar_anuncio(p_anuncio_id uuid)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_anuncio public.anuncios;
begin
  select * into v_anuncio from public.anuncios where id = p_anuncio_id for update;
  if v_anuncio.id is null or not privado.tengo_rol(v_anuncio.gym_id, 'admin') then
    perform privado.rechazar('sin_permiso', 'Solo el admin del gym quita anuncios');
  end if;

  delete from public.anuncios where id = p_anuncio_id;

  perform privado.auditar(v_anuncio.gym_id, 'quitar_anuncio', 'anuncios', v_anuncio.id,
    jsonb_build_object('titulo', v_anuncio.titulo, 'hasta', v_anuncio.hasta), null);
end;
$$;

revoke all on function public.publicar_anuncio(uuid, text, text, date) from public, anon;
revoke all on function public.quitar_anuncio(uuid) from public, anon;
grant execute on function public.publicar_anuncio(uuid, text, text, date) to authenticated;
grant execute on function public.quitar_anuncio(uuid) to authenticated;
