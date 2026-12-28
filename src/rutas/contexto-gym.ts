import { createContext, useContext } from 'react'

export type Gym = {
  /** El slug de la URL. En F1-02 se agregan los datos del gym leídos de la base. */
  slug: string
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
