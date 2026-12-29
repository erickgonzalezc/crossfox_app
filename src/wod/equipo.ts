/** F4-09: el equipamiento del box. */

export const CATEGORIAS_EQUIPO = ['barra', 'mancuerna', 'disco', 'kettlebell', 'balon', 'otro'] as const
export type CategoriaEquipo = (typeof CATEGORIAS_EQUIPO)[number]

export type Equipo = {
  id: string
  categoria: string
  nombre: string
  peso: number | null
  unidad: string
  cantidad: number
  notas: string
  activo: boolean
}

export const COLUMNAS_EQUIPO = 'id, categoria, nombre, peso, unidad, cantidad, notas, activo'

const LB_POR_KG = 2.20462

/** El mismo peso en la otra unidad, para quien piensa en kilos o en libras. */
export function otraUnidad(peso: number, unidad: 'kg' | 'lb') {
  return unidad === 'kg'
    ? { peso: peso * LB_POR_KG, unidad: 'lb' as const }
    : { peso: peso / LB_POR_KG, unidad: 'kg' as const }
}
