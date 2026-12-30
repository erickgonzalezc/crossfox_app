import type { Session } from '@supabase/supabase-js'

/**
 * F1-18: la cuenta entró con una contraseña temporal que le dio el admin.
 * La marca la pone la base en app_metadata (el usuario no la puede cambiar)
 * y la quita sola cuando la persona pone su propia contraseña.
 */
export function tieneClaveTemporal(sesion: Session): boolean {
  return Boolean(sesion.user.app_metadata?.clave_temporal_en)
}
