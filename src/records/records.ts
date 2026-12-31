// F7-04: los récords personales. Cada marca es de un movimiento del catálogo
// y se mide como dice el movimiento (movimientos.medida). El récord no se
// guarda: es la mejor marca, y "mejor" depende de la medida (en tiempo, la
// menor; en lo demás, la mayor).

import { formatearTiempo } from '@/wod/resultado'
import type { Unidad } from '@/wod/wod'

export type Marca = {
  id: string
  movimiento_id: string
  fecha: string
  repeticiones: number | null
  valor: number
  unidad: string
  notas: string
}

export const COLUMNAS_MARCA = 'id, movimiento_id, fecha, repeticiones, valor, unidad, notas'

/** Topes de la base (migración 20261231120000_records_personales). */
export const NOTAS_MARCA_MAX = 300
export const VALOR_MAX = 99999

/** Las repeticiones más comunes de una marca de peso (1RM, 3RM, 5RM...). */
export const REPETICIONES_COMUNES = [1, 2, 3, 5, 10] as const

const KG_POR_LB = 0.45359237

/** La unidad que guarda la base según la medida (en peso, la elige el atleta). */
export function unidadDe(medida: string, peso: Unidad): string {
  return medida === 'peso' ? peso : medida === 'tiempo' ? 'seg' : medida === 'distancia' ? 'm' : medida === 'calorias' ? 'cal' : 'reps'
}

/** El valor en la unidad pedida: solo cambian los pesos (kg ↔ lb). */
export function convertir(valor: number, de: string, a: string) {
  if (de === a || !['kg', 'lb'].includes(de) || !['kg', 'lb'].includes(a)) return valor
  return de === 'lb' ? valor * KG_POR_LB : valor / KG_POR_LB
}

/** ¿a es mejor que b? En tiempo gana el menor. */
export const esMejor = (medida: string, a: number, b: number) => (medida === 'tiempo' ? a < b : a > b)

/** La mejor de una lista (ya en la misma unidad), o null. */
export function mejorMarca<T extends { valor: number }>(medida: string, marcas: T[]): T | null {
  return marcas.reduce<T | null>((mejor, m) => (!mejor || esMejor(medida, m.valor, mejor.valor) ? m : mejor), null)
}

/** "102.5 kg", "15 reps", "7:45", "2000 m", "50 cal". */
export function formatearValor(valor: number, unidad: string) {
  if (unidad === 'seg') return formatearTiempo(Math.round(valor))
  const numero = Number.isInteger(valor) ? String(valor) : valor.toFixed(1).replace(/\.0$/, '')
  return `${numero} ${unidad}`
}

/** El nombre corto de una marca de peso: "1RM", "3RM". */
export const nombreRepeticiones = (n: number) => `${n}RM`
