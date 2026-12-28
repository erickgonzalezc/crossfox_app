import { createContext, useContext } from 'react'

/** Lo público del gym de la URL, leído con gym_publico() (F1-02). */
export type Gym = {
  slug: string
  nombre: string
  /** Color de acento ya corregido para que se lea bien (src/tema/acento.ts). */
  acento: string
  /** Ruta del logo en Storage. Los archivos llegan en F1-05. */
  logoPath: string | null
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
