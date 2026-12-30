import { Megaphone, X } from 'lucide-react'
import { useEffect, useState } from 'react'
import { useTranslation } from 'react-i18next'

import { fechaHoy } from '@/i18n/formato'
import { supabase } from '@/lib/supabase'
import { useMembresia } from '@/sesion/contexto-membresia'

type Anuncio = { id: string; titulo: string; mensaje: string; hasta: string | null }

/** Los que este celular ya ocultó, por gym. */
const llaveOcultos = (gymId: string) => `anuncios-ocultos:${gymId}`

function leerOcultos(gymId: string): string[] {
  try {
    const guardado = JSON.parse(localStorage.getItem(llaveOcultos(gymId)) ?? '[]')
    return Array.isArray(guardado) ? guardado.filter((x) => typeof x === 'string') : []
  } catch {
    return []
  }
}

/**
 * F6-08: los anuncios vigentes del gym, arriba de Inicio (atleta) y de Hoy
 * (staff). Cada quien puede ocultar uno en su celular; el admin los publica y
 * los quita en Gestión. La base solo entrega los vigentes, salvo al admin, que
 * también lee los vencidos: por eso se filtran aquí también.
 */
export function AnunciosDelGym() {
  const { t } = useTranslation()
  const { gymId } = useMembresia()
  const [anuncios, setAnuncios] = useState<Anuncio[]>([])
  const [ocultos, setOcultos] = useState(() => leerOcultos(gymId))

  useEffect(() => {
    let vigente = true
    supabase
      .from('anuncios')
      .select('id, titulo, mensaje, hasta')
      .eq('gym_id', gymId)
      .order('creado_en', { ascending: false })
      .limit(10)
      .then(({ data }) => vigente && setAnuncios(data ?? []))
    return () => {
      vigente = false
    }
  }, [gymId])

  const hoy = fechaHoy()
  const visibles = anuncios.filter((a) => (!a.hasta || a.hasta >= hoy) && !ocultos.includes(a.id))
  if (visibles.length === 0) return null

  const ocultar = (id: string) => {
    // Solo se guardan los que todavía existen, para que la lista no crezca sin fin.
    const siguiente = [...ocultos.filter((o) => anuncios.some((a) => a.id === o)), id]
    setOcultos(siguiente)
    try {
      localStorage.setItem(llaveOcultos(gymId), JSON.stringify(siguiente))
    } catch {
      // Sin almacenamiento (modo privado): se oculta solo mientras la página esté abierta.
    }
  }

  return (
    <ul className="flex flex-col gap-2" aria-label={t('anuncios.titulo')}>
      {visibles.map((a) => (
        <li key={a.id} className="flex items-start gap-3 rounded-2xl border border-info bg-card p-4">
          <Megaphone className="mt-0.5 size-5 shrink-0 text-info" aria-hidden />
          <div className="flex min-w-0 flex-1 flex-col gap-1">
            <span className="font-semibold">{a.titulo}</span>
            {a.mensaje && <p className="text-sm whitespace-pre-line text-muted-foreground">{a.mensaje}</p>}
          </div>
          <button
            type="button"
            onClick={() => ocultar(a.id)}
            aria-label={t('anuncios.ocultar', { titulo: a.titulo })}
            title={t('anuncios.ocultarCorto')}
            className="-m-1 rounded-lg p-1 text-muted-foreground hover:text-foreground"
          >
            <X className="size-4" aria-hidden />
          </button>
        </li>
      ))}
    </ul>
  )
}
