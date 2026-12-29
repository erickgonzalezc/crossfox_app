// El WOD (F4-01): lo que comparten el editor del staff y la pantalla del atleta.

export const FORMATOS = ['for_time', 'amrap', 'emom', 'otro'] as const
export type Formato = (typeof FORMATOS)[number]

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
}
export const COLUMNAS_WOD =
  'id, fecha, tipo_clase_id, titulo, calentamiento, fuerza_skill, formato, descripcion, rx, scaled, time_cap_min, notas'
