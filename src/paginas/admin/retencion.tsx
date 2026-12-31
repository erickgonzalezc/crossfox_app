import { useEffect, useState } from 'react'
import { useTranslation } from 'react-i18next'

import { Aviso } from '@/components/formulario'
import { formatearMes } from '@/i18n/formato'
import { supabase } from '@/lib/supabase'
import { useMembresia } from '@/sesion/contexto-membresia'

type Fila = { cohorte: string; mes: number; atletas: number; activos: number }
type Cohorte = { cohorte: string; atletas: number; activos: number[] }

/** Cuántos meses de cohortes se muestran. */
const MESES = 12

const porcentaje = (parte: number, total: number) => (total > 0 ? Math.round((parte / total) * 100) : 0)

/**
 * F6-10, en Gestión: retención por cohorte. Cada fila son los atletas que
 * entraron en un mes (su primera membresía) y cada columna, qué parte sigue
 * con plan N meses después. El color más fuerte es más gente que se quedó.
 * Las cuentas las hace retencion_cohortes() en la base; solo el admin.
 */
export function Retencion() {
  const { t } = useTranslation()
  const { gymId } = useMembresia()
  const [cohortes, setCohortes] = useState<Cohorte[] | null>(null)
  const [error, setError] = useState(false)

  useEffect(() => {
    let vigente = true
    supabase.rpc('retencion_cohortes', { p_gym_id: gymId, p_meses: MESES }).then(({ data, error }) => {
      if (!vigente) return
      if (error) return setError(true)
      const porMes = new Map<string, Cohorte>()
      for (const fila of (data ?? []) as Fila[]) {
        const c = porMes.get(fila.cohorte) ?? { cohorte: fila.cohorte, atletas: fila.atletas, activos: [] }
        c.activos[fila.mes] = fila.activos
        porMes.set(fila.cohorte, c)
      }
      // Lo más reciente arriba.
      setCohortes([...porMes.values()].sort((a, b) => b.cohorte.localeCompare(a.cohorte)))
    })
    return () => {
      vigente = false
    }
  }, [gymId])

  if (error) return <Aviso tipo="error">{t('retencion.error')}</Aviso>
  if (!cohortes) return <div className="h-64" aria-busy="true" />

  const columnas = Math.max(0, ...cohortes.map((c) => c.activos.length))

  return (
    <section className="flex flex-col gap-4">
      <div className="flex max-w-2xl flex-col gap-1">
        <h2 className="titulo text-2xl">{t('retencion.titulo')}</h2>
        <p className="text-sm text-muted-foreground">{t('retencion.detalle')}</p>
      </div>

      {cohortes.length === 0 ? (
        <p className="text-sm text-muted-foreground">{t('retencion.sinDatos')}</p>
      ) : (
        <div className="overflow-x-auto rounded-2xl border bg-card">
          <table className="w-full border-collapse text-sm">
            <caption className="sr-only">{t('retencion.titulo')}</caption>
            <thead>
              <tr className="text-xs text-muted-foreground">
                <th scope="col" className="sticky left-0 bg-card px-3 py-2 text-left font-semibold">
                  {t('retencion.entraron')}
                </th>
                <th scope="col" className="px-2 py-2 text-right font-semibold">
                  {t('retencion.atletas')}
                </th>
                {Array.from({ length: columnas }, (_, mes) => (
                  <th key={mes} scope="col" className="min-w-14 px-1 py-2 text-center font-semibold">
                    {mes === 0 ? t('retencion.mesEntrada') : t('retencion.mesN', { n: mes })}
                  </th>
                ))}
              </tr>
            </thead>
            <tbody>
              {cohortes.map((c) => (
                <tr key={c.cohorte} className="border-t">
                  <th scope="row" className="sticky left-0 bg-card px-3 py-2 text-left font-semibold whitespace-nowrap first-letter:uppercase">
                    {formatearMes(c.cohorte)}
                  </th>
                  <td className="px-2 py-2 text-right">{c.atletas}</td>
                  {Array.from({ length: columnas }, (_, mes) => {
                    const activos = c.activos[mes]
                    if (activos === undefined) return <td key={mes} />
                    const p = porcentaje(activos, c.atletas)
                    return (
                      <td key={mes} className="p-0.5">
                        <span
                          className="flex flex-col items-center rounded-md py-1.5 leading-tight"
                          style={{ background: `color-mix(in oklab, var(--primary) ${Math.round(p * 0.85)}%, transparent)` }}
                          title={t('retencion.celda', { activos, atletas: c.atletas, p })}
                        >
                          <span className="font-semibold">{p}%</span>
                          <span className="text-[11px] opacity-80">{activos}</span>
                        </span>
                      </td>
                    )
                  })}
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
      <p className="max-w-2xl text-xs text-muted-foreground">{t('retencion.comoSeCuenta')}</p>
    </section>
  )
}
