// El WOD (F4-01): lo que comparten el editor del staff y la pantalla del atleta.

export const FORMATOS = ['for_time', 'amrap', 'emom', 'otro'] as const
export type Formato = (typeof FORMATOS)[number]

/** Los pesos del WOD: kilos o libras, según el equipo del box. */
export const UNIDADES = ['kg', 'lb'] as const
export type Unidad = (typeof UNIDADES)[number]

export type Wod = {
  id: string
  fecha: string
  tipo_clase_id: string | null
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
}
export const COLUMNAS_WOD =
  'id, fecha, tipo_clase_id, titulo, calentamiento, fuerza_skill, formato, descripcion, rx, scaled, time_cap_min, notas, unidad_peso'
