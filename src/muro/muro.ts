// F7-07: el muro del gym. Se lee con muro() (la base arma cada publicación
// con lo justo) y se escribe con publicar_en_muro(), reaccionar(),
// ocultar_publicacion() y borrar_publicacion().

import { supabase } from '@/lib/supabase'
import type { Resultado } from '@/wod/resultado'

export const REACCIONES = ['fuego', 'fuerza', 'aplauso'] as const
export type Reaccion = (typeof REACCIONES)[number]
export const EMOJI: Record<Reaccion, string> = { fuego: '🔥', fuerza: '💪', aplauso: '👏' }

export type TipoPublicacion = 'noticia' | 'evento' | 'resultado'

export type Publicacion = {
  id: string
  tipo: TipoPublicacion
  cuerpo: string
  fecha_evento: string | null
  creado_en: string
  oculta: boolean
  autor_id: string | null
  autor: string | null
  resultado: {
    atleta: string | null
    wod: string
    fecha: string | null
    formato: string
    unidad_peso: string
    escala: string
    tiempo_seg: number | null
    rondas: number | null
    reps: number | null
    peso: number | null
    marcador: string | null
  } | null
  reacciones: Record<Reaccion, number>
  mia: Reaccion | null
}

/** Tope de la base (migración 20261231140000_muro). */
export const TEXTO_MAX = 2000
/** Cuántas se piden cada vez. */
export const POR_PAGINA = 20

export async function cargarMuro(gymId: string, antes?: string): Promise<Publicacion[]> {
  const { data, error } = await supabase.rpc('muro', { p_gym_id: gymId, p_antes: antes, p_limite: POR_PAGINA })
  if (error) throw error
  return (data ?? []) as Publicacion[]
}

/** El resultado de una publicación con la forma que usa textoResultado(). */
export function comoResultado(r: NonNullable<Publicacion['resultado']>): Resultado {
  return {
    id: '',
    wod_id: '',
    escala: r.escala,
    tiempo_seg: r.tiempo_seg,
    rondas: r.rondas,
    reps: r.reps,
    peso: r.peso,
    marcador: r.marcador,
    notas: '',
  }
}
