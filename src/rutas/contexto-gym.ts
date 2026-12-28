import { createContext, useContext } from 'react'

export type Gym = {
  /** El slug de la URL. */
  slug: string
  /** Color de acento del gym (src/tema/acento.ts). */
  acento: string
  // En F1-02 se agregan el nombre y el logo, leídos de la tabla gyms.
}

export const GymContext = createContext<Gym | null>(null)

/** El gym de la URL actual. Solo funciona dentro de las rutas /{gym}/... */
export function useGym(): Gym {
  const gym = useContext(GymContext)
  if (!gym) {
    throw new Error('useGym() se usó fuera de una ruta /{gym}/...')
  }
  return gym
}
