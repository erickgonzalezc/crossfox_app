import { supabase } from '@/lib/supabase'

// El enlace de invitación (F1-04) se abre antes de tener sesión. El token se
// guarda en este navegador para aceptarlo solo al entrar o al crear la cuenta.

const llave = (slug: string) => `invitacion:${slug}`

export function guardarInvitacion(slug: string, token: string) {
  try {
    localStorage.setItem(llave(slug), token)
  } catch {
    // Sin almacenamiento (modo privado estricto): queda en los datos de la cuenta.
  }
}

export function leerInvitacion(slug: string): string | null {
  try {
    return localStorage.getItem(llave(slug))
  } catch {
    return null
  }
}

export function olvidarInvitacion(slug: string) {
  try {
    localStorage.removeItem(llave(slug))
  } catch {
    // nada que borrar
  }
}

export type InvitacionPublica = { correo: string; roles: string[]; expiraEn: string }

/** La invitación vigente de ese token, o null si no existe, venció, se usó o se anuló. */
export async function verInvitacion(slug: string, token: string): Promise<InvitacionPublica | null> {
  const { data, error } = await supabase.rpc('invitacion_publica', { p_slug: slug, p_token: token })
  if (error) throw error
  const fila = data[0]
  return fila ? { correo: fila.correo, roles: fila.roles, expiraEn: fila.expira_en } : null
}

/**
 * Acepta la invitación guardada, si hay. Devuelve 'aceptada', 'no-hay' o
 * 'no-sirve' (otro correo, vencida o ya usada; se olvida para no reintentar).
 */
export async function aceptarInvitacionGuardada(
  slug: string,
  token: string | null,
): Promise<'aceptada' | 'no-hay' | 'no-sirve'> {
  if (!token) return 'no-hay'
  const { error } = await supabase.rpc('aceptar_invitacion', { p_slug: slug, p_token: token })
  olvidarInvitacion(slug)
  return error ? 'no-sirve' : 'aceptada'
}
