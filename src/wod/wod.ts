// El WOD (F4-01): lo que comparten el editor del staff y la pantalla del atleta.

export const FORMATOS = ['for_time', 'amrap', 'emom', 'otro'] as const
export type Formato = (typeof FORMATOS)[number]

/** Los pesos del WOD: kilos o libras, según el equipo del box. */
export const UNIDADES = ['kg', 'lb'] as const
export type Unidad = (typeof UNIDADES)[number]

export type Wod = {
  id: string
  /** null = un WOD de la biblioteca (F4-07). */
  fecha: string | null
  tipo_clase_id: string | null
  ciclo_id: string | null
  /** F4-10: el atleta de un WOD personal (plan con programa personal); null = el de las clases. */
  miembro_id: string | null
  titulo: string
  calentamiento: string
  fuerza_skill: string
  formato: string
  descripcion: string
  rx: string
  scaled: string
  time_cap_min: number | null
  notas: string
  unidad_peso: string
  wod_movimientos: MovimientoWod[]
}
// Un solo literal: así supabase-js deduce el tipo de la consulta.
export const COLUMNAS_WOD =
  'id, fecha, tipo_clase_id, ciclo_id, miembro_id, titulo, calentamiento, fuerza_skill, formato, descripcion, rx, scaled, time_cap_min, notas, unidad_peso, wod_movimientos(movimiento_id, parte, orden, prescripcion, movimientos(nombre))'

/** F4-06: las partes del WOD que llevan movimientos del catálogo. */
export const PARTES = ['calentamiento', 'fuerza', 'wod'] as const
export type Parte = (typeof PARTES)[number]

export const CATEGORIAS_MOVIMIENTO = ['halterofilia', 'fuerza', 'gimnasticos', 'cardio', 'pesas', 'otro'] as const
export type CategoriaMovimiento = (typeof CATEGORIAS_MOVIMIENTO)[number]
export const MEDIDAS = ['peso', 'reps', 'tiempo', 'distancia', 'calorias'] as const
export type Medida = (typeof MEDIDAS)[number]

export type Movimiento = { id: string; nombre: string; categoria: string; medida: string; activo: boolean }
export const COLUMNAS_MOVIMIENTO = 'id, nombre, categoria, medida, activo'

/** Un movimiento dentro de una parte del WOD, con su prescripción. */
export type MovimientoWod = {
  movimiento_id: string
  parte: string
  orden: number
  prescripcion: string
  movimientos: { nombre: string } | null
}

/** Los movimientos de una parte, en su orden. */
export function movimientosDe(wod: Wod, parte: Parte) {
  return wod.wod_movimientos.filter((m) => m.parte === parte).sort((a, b) => a.orden - b.orden)
}
