import { supabase } from '@/lib/supabase'

export type MiMembresia = {
  id: string
  gymId: string
  roles: string[]
  estado: 'pendiente' | 'activo' | 'inactivo'
}

/**
 * Mi fila de miembros en el gym del slug, o null si no soy miembro.
 * RLS solo deja leer la propia fila (y ninguna si estoy inactivo).
 */
export async function cargarMiMembresia(slug: string, usuarioId: string): Promise<MiMembresia | null> {
  const { data, error } = await supabase
    .from('miembros')
    .select('id, gym_id, roles, estado, gyms!inner(slug)')
    .eq('usuario_id', usuarioId)
    .eq('gyms.slug', slug)
    .maybeSingle()

  if (error) {
    throw error
  }
  return data ? { id: data.id, gymId: data.gym_id, roles: data.roles, estado: data.estado as MiMembresia['estado'] } : null
}

export const esStaff = (m: MiMembresia) => m.roles.includes('admin') || m.roles.includes('coach')
