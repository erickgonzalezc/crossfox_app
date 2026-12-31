import { ChevronLeft } from 'lucide-react'
import { useEffect, useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'

import { Aviso } from '@/components/formulario'
import { formatearDia } from '@/i18n/formato'
import { supabase } from '@/lib/supabase'
import { useGym } from '@/rutas/contexto-gym'
import { rutasAtleta } from '@/rutas/rutas'
import { useMembresia } from '@/sesion/contexto-membresia'
import { COLUMNAS_RESULTADO, textoResultado, type Resultado } from '@/wod/resultado'
import type { Formato } from '@/wod/wod'

type Fila = Resultado & {
  wods: { fecha: string | null; titulo: string; formato: string; unidad_peso: string } | null
}

/** Cuántos se muestran: alcanza para más de un año de entrenos. */
const LIMITE = 300

/**
 * /{gym}/wod/results (F7-03): el historial de resultados del atleta, del más
 * reciente al más viejo. Solo los suyos: la base no le entrega los de otros (F7-02).
 */
export function MisResultados() {
  const { t } = useTranslation()
  const { id: miembroId } = useMembresia()
  const { slug } = useGym()
  const [filas, setFilas] = useState<Fila[] | null>(null)
  const [error, setError] = useState(false)

  useEffect(() => {
    let vigente = true
    supabase
      .from('resultados')
      .select(`${COLUMNAS_RESULTADO}, wods(fecha, titulo, formato, unidad_peso)`)
      .eq('miembro_id', miembroId)
      .order('creado_en', { ascending: false })
      .limit(LIMITE)
      .then(({ data, error: e }) => {
        if (!vigente) return
        if (e) return setError(true)
        // Por la fecha del WOD, no por cuándo se anotó.
        const orden = [...(data ?? [])].sort((a, b) => (b.wods?.fecha ?? '').localeCompare(a.wods?.fecha ?? ''))
        setFilas(orden)
      })
    return () => {
      vigente = false
    }
  }, [miembroId])

  return (
    <section className="mx-auto flex w-full max-w-md flex-col gap-5">
      <Link
        to={rutasAtleta.wod(slug)}
        className="-mb-2 flex items-center gap-1 self-start text-sm font-semibold text-muted-foreground hover:text-foreground"
      >
        <ChevronLeft className="size-4" aria-hidden />
        {t('pantallas.wod')}
      </Link>
      <h1 className="titulo text-[34px]">{t('resultado.historialTitulo')}</h1>

      {error && <Aviso tipo="error">{t('resultado.errorCarga')}</Aviso>}
      {!filas ? (
        !error && <div className="h-64" aria-busy="true" />
      ) : filas.length === 0 ? (
        <p className="rounded-2xl border bg-card p-5 text-sm text-muted-foreground">{t('resultado.historialVacio')}</p>
      ) : (
        <ul className="flex flex-col gap-2">
          {filas.map((f) => (
            <li key={f.id} className="flex flex-col gap-1 rounded-2xl border bg-card p-4">
              <span className="text-xs font-semibold tracking-wide text-muted-foreground uppercase">
                {f.wods?.fecha ? formatearDia(f.wods.fecha) : '—'}
                {f.wods ? ` · ${t(`wod.formato.${f.wods.formato as Formato}`)}` : ''}
              </span>
              <span className="font-semibold">{f.wods?.titulo ?? '—'}</span>
              <span className="titulo text-lg">{textoResultado(f, f.wods?.unidad_peso ?? 'kg', t)}</span>
              {f.notas && <span className="text-sm whitespace-pre-line text-muted-foreground">{f.notas}</span>}
            </li>
          ))}
        </ul>
      )}
    </section>
  )
}
