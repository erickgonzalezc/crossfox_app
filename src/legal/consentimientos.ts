import { supabase } from '@/lib/supabase'
import { TEXTOS_LEGALES, type TipoConsentimiento } from './textos'

/** Aceptación vigente: la versión de hoy del texto, sin revocar. */
export type Aceptacion = { aceptadoEn: string; version: string }

export type MisConsentimientos = Partial<Record<TipoConsentimiento, Aceptacion>>

/** Mis aceptaciones vigentes en este gym, por tipo. */
export async function cargarMisConsentimientos(miembroId: string): Promise<MisConsentimientos> {
  const { data, error } = await supabase
    .from('consentimientos')
    .select('tipo, version_documento, aceptado_en')
    .eq('miembro_id', miembroId)
    .is('revocado_en', null)
  if (error) throw error

  const mios: MisConsentimientos = {}
  for (const fila of data) {
    const tipo = fila.tipo as TipoConsentimiento
    if (TEXTOS_LEGALES[tipo]?.version === fila.version_documento) {
      mios[tipo] = { aceptadoEn: fila.aceptado_en, version: fila.version_documento }
    }
  }
  return mios
}

export async function aceptarConsentimiento(gymId: string, tipo: TipoConsentimiento): Promise<void> {
  const { error } = await supabase.rpc('aceptar_consentimiento', {
    p_gym_id: gymId,
    p_tipo: tipo,
    p_version: TEXTOS_LEGALES[tipo].version,
  })
  if (error) throw error
}

/**
 * Se revocan los permisos opcionales: datos de salud (se borra la ficha) y
 * publicar resultados (F7-06: salen del muro). El descargo no se revoca.
 */
export async function revocarConsentimiento(gymId: string, tipo: 'datos_salud' | 'publicar_resultados'): Promise<void> {
  const { error } = await supabase.rpc('revocar_consentimiento', { p_gym_id: gymId, p_tipo: tipo })
  if (error) throw error
}
