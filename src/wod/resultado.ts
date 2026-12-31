// F7-01: el resultado de un atleta en un WOD. Lo comparten el formulario
// (mi-resultado.tsx) y el historial (paginas/resultados.tsx).

import type { TFunction } from 'i18next'

export type Escala = 'rx' | 'scaled'

export type Resultado = {
  id: string
  wod_id: string
  escala: string
  tiempo_seg: number | null
  rondas: number | null
  reps: number | null
  peso: number | null
  marcador: string | null
  notas: string
}

export const COLUMNAS_RESULTADO = 'id, wod_id, escala, tiempo_seg, rondas, reps, peso, marcador, notas'

/** Topes de la base (migración 20261231110000_resultados). */
export const NOTAS_MAX = 500
export const MARCADOR_MAX = 60
export const TIEMPO_MAX_SEG = 36000

/** 312 → "5:12"; 3725 → "1:02:05". */
export function formatearTiempo(seg: number) {
  const h = Math.floor(seg / 3600)
  const m = Math.floor((seg % 3600) / 60)
  const s = String(seg % 60).padStart(2, '0')
  return h ? `${h}:${String(m).padStart(2, '0')}:${s}` : `${m}:${s}`
}

/**
 * "5:12", "5", "1:02:05" o "312s"... → segundos. Un número solo cuenta como
 * minutos (lo más común al anotar). null si no se entiende o está fuera de rango.
 */
export function leerTiempo(texto: string): number | null {
  const limpio = texto.trim()
  if (!/^\d{1,3}(:\d{1,2}){0,2}$/.test(limpio)) return null
  const partes = limpio.split(':').map(Number)
  if (partes.slice(1).some((p) => p > 59)) return null
  const seg =
    partes.length === 1
      ? partes[0] * 60
      : partes.length === 2
        ? partes[0] * 60 + partes[1]
        : partes[0] * 3600 + partes[1] * 60 + partes[2]
  return seg >= 1 && seg <= TIEMPO_MAX_SEG ? seg : null
}

/** El resultado en una línea: "5:12 · 43 kg · Rx". */
export function textoResultado(r: Resultado, unidad: string, t: TFunction) {
  const partes: string[] = []
  if (r.tiempo_seg != null) partes.push(formatearTiempo(r.tiempo_seg))
  if (r.rondas != null || r.reps != null)
    partes.push(t('resultado.rondasYReps', { rondas: r.rondas ?? 0, reps: r.reps ?? 0 }))
  if (r.marcador) partes.push(r.marcador)
  if (r.peso != null) partes.push(`${Number(r.peso)} ${unidad === 'lb' ? 'lb' : 'kg'}`)
  partes.push(t(r.escala === 'scaled' ? 'wod.scaled' : 'wod.rx'))
  return partes.join(' · ')
}

/** Rx va antes que Scaled; luego, mejor primero según el formato del WOD (la pizarra de la clase, F7-05). */
export function compararResultados(formato: string) {
  const menos = (a: number | null, b: number | null) => (a ?? Infinity) - (b ?? Infinity)
  const mas = (a: number | null, b: number | null) => (b ?? -1) - (a ?? -1)
  return (a: Resultado, b: Resultado) => {
    if (a.escala !== b.escala) return a.escala === 'rx' ? -1 : 1
    if (formato === 'for_time') {
      // Los que terminaron, por tiempo; los del time cap, por rondas y reps.
      return menos(a.tiempo_seg, b.tiempo_seg) || mas(a.rondas, b.rondas) || mas(a.reps, b.reps) || mas(a.peso, b.peso)
    }
    if (formato === 'amrap') return mas(a.rondas, b.rondas) || mas(a.reps, b.reps) || mas(a.peso, b.peso)
    return mas(a.peso, b.peso)
  }
}
