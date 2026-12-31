import { ChevronDown, ChevronUp } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'

import type { WodGuardado } from './sin-senal'
import { MiResultado } from './mi-resultado'
import { VistaWod } from './vista-wod'
import type { Wod } from './wod'

/**
 * Los WOD de un día para el atleta: primero el de la clase que reservó, luego
 * el de todas las clases y luego los de los demás tipos (F4-04).
 *
 * F4-10: si el atleta tiene programa personal ese día, va el suyo ("Tu
 * programa") y los de las clases quedan detrás de un botón, por si los quiere ver.
 *
 * Con conResultado, bajo cada WOD va "Mi resultado" (F7-01). La copia sin
 * señal no lo lleva: anotar necesita la base.
 */
export function ListaWods({ datos, conResultado = false }: { datos: WodGuardado; conResultado?: boolean }) {
  const { t } = useTranslation()
  const [verClases, setVerClases] = useState(false)
  const tipos = new Map(datos.tipos)
  const misTipos = new Set(datos.misTipos)
  const orden = (w: Wod) => (w.tipo_clase_id && misTipos.has(w.tipo_clase_id) ? 0 : w.tipo_clase_id ? 2 : 1)
  const paraQuien = (w: Wod) => (w.tipo_clase_id ? (tipos.get(w.tipo_clase_id) ?? '—') : t('editorWod.todasLasClases'))
  // Una copia sin señal guardada antes de F4-10 no trae miembro_id: cuenta como general.
  const personales = datos.wods.filter((w) => w.miembro_id)
  const generales = datos.wods.filter((w) => !w.miembro_id).sort((a, b) => orden(a) - orden(b))

  const tarjeta = (w: Wod, para: string) => (
    <div key={w.id} className="flex flex-col gap-4 rounded-2xl border bg-card p-4">
      <VistaWod wod={w} paraQuien={para} />
      {conResultado && <MiResultado wod={w} />}
    </div>
  )

  if (personales.length === 0) return generales.map((w) => tarjeta(w, paraQuien(w)))

  return (
    <>
      {personales.map((w) => tarjeta(w, t('programa.tuPrograma')))}
      {generales.length > 0 && (
        <>
          <button
            type="button"
            aria-expanded={verClases}
            onClick={() => setVerClases((v) => !v)}
            className="flex items-center gap-1.5 self-center text-sm font-semibold text-primary"
          >
            {verClases ? <ChevronUp aria-hidden className="size-4" /> : <ChevronDown aria-hidden className="size-4" />}
            {t(verClases ? 'programa.ocultarClases' : 'programa.verClases')}
          </button>
          {verClases && generales.map((w) => tarjeta(w, paraQuien(w)))}
        </>
      )}
    </>
  )
}
