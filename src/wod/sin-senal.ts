// F4-08: el WOD del día guardado en el celular, para abrirlo sin señal.
//
// La app guarda el WOD de hoy cada vez que el atleta entra con señal. Sin
// señal, la pantalla del WOD (o, si ni la sesión ni la membresía cargan, una
// pantalla aparte) muestra lo guardado. Es una copia de lo que el atleta ya
// podía leer: nada del día siguiente. Se borra al cerrar sesión, para que en
// un celular compartido no quede nada.

import type { Gym } from '@/rutas/contexto-gym'

import type { Wod } from './wod'

const PREFIJO = 'sin-senal:'

/** Lo que se guarda del WOD de un día. */
export type WodGuardado = {
  fecha: string
  /** Cuándo se guardó (ISO), para decir de cuándo es la copia. */
  guardadoEn: string
  wods: Wod[]
  /** id → nombre de los tipos de clase. */
  tipos: [string, string][]
  /** Los tipos de las clases que el atleta reservó ese día. */
  misTipos: string[]
}

function guardar(clave: string, valor: unknown) {
  try {
    localStorage.setItem(PREFIJO + clave, JSON.stringify(valor))
  } catch {
    // Sin espacio o en modo privado: sin copia, la app sigue igual.
  }
}

function leer<T>(clave: string): T | null {
  try {
    const texto = localStorage.getItem(PREFIJO + clave)
    return texto ? (JSON.parse(texto) as T) : null
  } catch {
    return null
  }
}

export const guardarWod = (slug: string, wod: WodGuardado) => guardar(`wod:${slug}`, wod)
export const leerWod = (slug: string) => leer<WodGuardado>(`wod:${slug}`)
export const guardarGym = (gym: Gym) => guardar(`gym:${gym.slug}`, gym)
export const leerGym = (slug: string) => leer<Gym>(`gym:${slug}`)

/** Borra todo lo guardado (al cerrar sesión). */
export function borrarTodo() {
  try {
    Object.keys(localStorage)
      .filter((k) => k.startsWith(PREFIJO))
      .forEach((k) => localStorage.removeItem(k))
  } catch {
    // Nada que borrar.
  }
}

/** Si un error es por falta de red (y no, por ejemplo, de permisos). */
export function esFallaDeRed(error: { message?: string } | null | undefined) {
  if (typeof navigator !== 'undefined' && !navigator.onLine) return true
  return /failed to fetch|networkerror|load failed|network request failed/i.test(error?.message ?? '')
}
