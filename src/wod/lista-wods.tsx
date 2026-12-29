import { useTranslation } from 'react-i18next'

import type { WodGuardado } from './sin-senal'
import { VistaWod } from './vista-wod'
import type { Wod } from './wod'

/**
 * Los WOD de un día para el atleta: primero el de la clase que reservó, luego
 * el de todas las clases y luego los de los demás tipos (F4-04).
 */
export function ListaWods({ datos }: { datos: WodGuardado }) {
  const { t } = useTranslation()
  const tipos = new Map(datos.tipos)
  const misTipos = new Set(datos.misTipos)
  const orden = (w: Wod) => (w.tipo_clase_id && misTipos.has(w.tipo_clase_id) ? 0 : w.tipo_clase_id ? 2 : 1)
  const paraQuien = (w: Wod) => (w.tipo_clase_id ? (tipos.get(w.tipo_clase_id) ?? '—') : t('editorWod.todasLasClases'))

  return [...datos.wods]
    .sort((a, b) => orden(a) - orden(b))
    .map((w) => <VistaWod key={w.id} wod={w} paraQuien={paraQuien(w)} className="rounded-2xl border bg-card p-4" />)
}
