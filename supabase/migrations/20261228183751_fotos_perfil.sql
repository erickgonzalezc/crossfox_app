-- F1-05: fotos de perfil en Supabase Storage (docs/reglas-de-acceso.md).
-- Bucket privado: los archivos se muestran con URLs firmadas que vencen.
-- Ruta: {gym_id}/{miembro_id}/{archivo}. Las políticas leen el gym y el
-- miembro de la ruta, igual que gym_id en las tablas.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('fotos-perfil', 'fotos-perfil', false, 1048576, array['image/jpeg', 'image/png', 'image/webp']);

-- Un segmento de la ruta como uuid, o null si no lo es. Así una ruta con otro
-- formato no rompe las políticas: simplemente no da acceso.
create function privado.uuid_o_nulo(p_texto text)
returns uuid
language sql
immutable
set search_path = ''
as $$
  select case
    when p_texto ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then p_texto::uuid
  end;
$$;

revoke all on function privado.uuid_o_nulo(text) from public, anon;
grant execute on function privado.uuid_o_nulo(text) to authenticated;

-- Ver: cualquier miembro (pendiente o activo) del gym de la ruta.
create policy "miembros ven las fotos de su gym"
on storage.objects for select to authenticated
using (
  bucket_id = 'fotos-perfil'
  and privado.mi_miembro(privado.uuid_o_nulo((storage.foldername(name))[1])) is not null
);

-- Subir, reemplazar y borrar: solo en mi propia carpeta {gym_id}/{mi miembro}/.
create policy "cada quien sube su foto"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'fotos-perfil'
  and (storage.foldername(name))[2]
    = privado.mi_miembro(privado.uuid_o_nulo((storage.foldername(name))[1]))::text
);

create policy "cada quien cambia su foto"
on storage.objects for update to authenticated
using (
  bucket_id = 'fotos-perfil'
  and (storage.foldername(name))[2]
    = privado.mi_miembro(privado.uuid_o_nulo((storage.foldername(name))[1]))::text
)
with check (
  bucket_id = 'fotos-perfil'
  and (storage.foldername(name))[2]
    = privado.mi_miembro(privado.uuid_o_nulo((storage.foldername(name))[1]))::text
);

create policy "cada quien borra su foto"
on storage.objects for delete to authenticated
using (
  bucket_id = 'fotos-perfil'
  and (storage.foldername(name))[2]
    = privado.mi_miembro(privado.uuid_o_nulo((storage.foldername(name))[1]))::text
);

-- El admin puede quitar una foto inapropiada de su gym.
create policy "admin borra fotos de su gym"
on storage.objects for delete to authenticated
using (
  bucket_id = 'fotos-perfil'
  and privado.tengo_rol(privado.uuid_o_nulo((storage.foldername(name))[1]), 'admin')
);

-- foto_path solo puede apuntar a la carpeta del propio miembro: nadie puede
-- poner como suya la foto de otra persona.
alter table public.miembros
  add constraint miembros_foto_path_propia check (
    foto_path is null
    or foto_path like gym_id::text || '/' || id::text || '/%'
  );
