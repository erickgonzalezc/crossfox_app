import type { Session } from '@supabase/supabase-js'
import { createContext, useContext } from 'react'

export type EstadoSesion =
  | { estado: 'cargando' }
  | { estado: 'sin-sesion' }
  | { estado: 'con-sesion'; sesion: Session }

export const SesionContext = createContext<EstadoSesion | null>(null)

/** La sesión de Supabase Auth: si hay alguien con la sesión iniciada en este navegador. */
export function useSesion(): EstadoSesion {
  const sesion = useContext(SesionContext)
  if (!sesion) {
    throw new Error('useSesion() se usó fuera de <ProveedorSesion>')
  }
  return sesion
}
