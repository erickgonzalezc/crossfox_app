import { useTranslation } from 'react-i18next'

import type { WodGuardado } from './sin-senal'
import { MiResultado } from './mi-resultado'
import { VistaWod } from './vista-wod'
import type { Wod } from './wod'

/**
 * Los WOD de un día para el atleta: primero el de la clase que reservó, luego
 * el de todas las clases y luego los de los demás tipos (F4-04).
 *
 * Con conResultado, bajo cada WOD va "Mi resultado" (F7-01). La copia sin
 * señal no lo lleva: anotar necesita la base.
 */
export function ListaWods({ datos, conResultado = false }: { datos: WodGuardado; conResultado?: boolean }) {
  const { t } = useTranslation()
  const tipos = new Map(datos.tipos)
  const misTipos = new Set(datos.misTipos)
  const orden = (w: Wod) => (w.tipo_clase_id && misTipos.has(w.tipo_clase_id) ? 0 : w.tipo_clase_id ? 2 : 1)
  const paraQuien = (w: Wod) => (w.tipo_clase_id ? (tipos.get(w.tipo_clase_id) ?? '—') : t('editorWod.todasLasClases'))

  return [...datos.wods]
    .sort((a, b) => orden(a) - orden(b))
    .map((w) => (
      <div key={w.id} className="flex flex-col gap-4 rounded-2xl border bg-card p-4">
        <VistaWod wod={w} paraQuien={paraQuien(w)} />
        {conResultado && <MiResultado wod={w} />}
      </div>
    ))
}
