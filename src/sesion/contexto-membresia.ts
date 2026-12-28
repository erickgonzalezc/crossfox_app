import { createContext, useContext } from 'react'

import type { MiMembresia } from './membresia'

/** Mi membresía en el gym de la URL. RequiereSesion la carga para toda la sección. */
export const MembresiaContext = createContext<MiMembresia | null>(null)

export function useMembresia(): MiMembresia {
  const membresia = useContext(MembresiaContext)
  if (!membresia) {
    throw new Error('useMembresia se usa dentro de RequiereSesion')
  }
  return membresia
}
