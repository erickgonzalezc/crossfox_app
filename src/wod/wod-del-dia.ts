import { supabase } from '@/lib/supabase'

import type { WodGuardado } from './sin-senal'
import { COLUMNAS_WOD } from './wod'

/**
 * El WOD de un día para el atleta (F4-04): los WOD, los nombres de los tipos
 * de clase y los tipos que reservó ese día. Lo usan la pantalla del WOD y la
 * copia para abrirlo sin señal (F4-08). Lanza el error de la consulta.
 */
export async function cargarWodDelDia(gymId: string, miembroId: string, dia: string): Promise<WodGuardado> {
  const [w, tc, r, s] = await Promise.all([
    // F4-10: el general y el personal propio. La base ya esconde los personales
    // de los demás atletas, pero no al staff que también entrena.
    supabase
      .from('wods')
      .select(COLUMNAS_WOD)
      .eq('gym_id', gymId)
      .eq('fecha', dia)
      .or(`miembro_id.is.null,miembro_id.eq.${miembroId}`),
    supabase.from('tipos_clase').select('id, nombre').eq('gym_id', gymId),
    supabase.from('reservas').select('sesion_id').eq('miembro_id', miembroId).eq('fecha_local', dia).neq('estado', 'cancelada'),
    supabase.from('sesiones').select('id, tipo_clase_id').eq('gym_id', gymId).eq('fecha_local', dia),
  ])
  if (w.error) throw w.error
  if (tc.error) throw tc.error
  const mias = new Set((r.data ?? []).map((x) => x.sesion_id))
  return {
    fecha: dia,
    guardadoEn: new Date().toISOString(),
    wods: w.data,
    tipos: tc.data.map((x) => [x.id, x.nombre]),
    misTipos: (s.data ?? []).filter((x) => mias.has(x.id) && x.tipo_clase_id).map((x) => x.tipo_clase_id as string),
  }
}
