import { ChevronLeft, ChevronRight } from 'lucide-react'
import { useEffect, useState, type ReactNode } from 'react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'

import { Aviso } from '@/components/formulario'
import { Button } from '@/components/ui/button'
import { fechaHoy, formatearHoraDelDia, formatearMes, formatearMonto, sumarMeses } from '@/i18n/formato'
import { supabase } from '@/lib/supabase'
import { useGym } from '@/rutas/contexto-gym'
import { rutasAdmin } from '@/rutas/rutas'
import { useMembresia } from '@/sesion/contexto-membresia'

/** Lo que devuelve resumen_mes (migración 20261230130000_resumen_y_retencion). */
type DatosResumen = {
  clases: { clases: number; cupos: number; ocupados: number; asistieron: number; no_shows: number }
  por_clase: { tipo: string; hora: string; clases: number; cupos: number; ocupados: number }[]
  ingresos: { moneda: 'CRC' | 'USD'; total: number; pagos: number }[]
  planes: { activos: number; por_vencer: number; vencieron: number }
  sin_venir: number
}

/** Cuántos meses atrás se puede mirar. */
const MESES_ATRAS = 12

const porcentaje = (parte: number, total: number) => (total > 0 ? Math.round((parte / total) * 100) : 0)

/**
 * F6-01, en Gestión: las cifras de un mes para el admin. Las clases cuentan
 * solo las que ya empezaron; los planes y los que dejaron de venir (F6-03) son
 * de hoy, no del mes elegido.
 */
export function Resumen() {
  const { t } = useTranslation()
  const gym = useGym()
  const { gymId } = useMembresia()
  const [esteMes] = useState(() => sumarMeses(fechaHoy(), 0))
  const [mes, setMes] = useState(esteMes)
  const [datos, setDatos] = useState<{ mes: string; resumen: DatosResumen } | null>(null)
  const [error, setError] = useState(false)

  useEffect(() => {
    let vigente = true
    supabase.rpc('resumen_mes', { p_gym_id: gymId, p_mes: mes }).then(({ data, error }) => {
      if (!vigente) return
      setError(!!error)
      if (!error) setDatos({ mes, resumen: data as unknown as DatosResumen })
    })
    return () => {
      vigente = false
    }
  }, [gymId, mes])

  const r = datos?.mes === mes ? datos.resumen : null

  return (
    <section className="flex max-w-2xl flex-col gap-4">
      <div className="flex items-center justify-between gap-2">
        <Button
          variant="outline"
          className="size-10 rounded-full p-0"
          aria-label={t('resumen.mesAnterior')}
          disabled={mes <= sumarMeses(esteMes, -MESES_ATRAS)}
          onClick={() => setMes(sumarMeses(mes, -1))}
        >
          <ChevronLeft aria-hidden />
        </Button>
        <h2 className="titulo text-2xl first-letter:uppercase">{formatearMes(mes)}</h2>
        <Button
          variant="outline"
          className="size-10 rounded-full p-0"
          aria-label={t('resumen.mesSiguiente')}
          disabled={mes >= esteMes}
          onClick={() => setMes(sumarMeses(mes, 1))}
        >
          <ChevronRight aria-hidden />
        </Button>
      </div>

      {error && <Aviso tipo="error">{t('resumen.error')}</Aviso>}
      {!r && !error && <div className="h-64" aria-busy="true" />}

      {r && (
        <>
          <div className="grid grid-cols-2 gap-3">
            <Cifra etiqueta={t('resumen.ingresos')}>
              {r.ingresos.length === 0
                ? formatearMonto(0)
                : r.ingresos.map((i) => <span key={i.moneda}>{formatearMonto(Number(i.total), i.moneda)}</span>)}
              <Detalle>{t('resumen.pagos', { count: r.ingresos.reduce((n, i) => n + i.pagos, 0) })}</Detalle>
            </Cifra>
            <Cifra etiqueta={t('resumen.ocupacion')}>
              {porcentaje(r.clases.ocupados, r.clases.cupos)}%
              <Detalle>{t('resumen.clases', { count: r.clases.clases })}</Detalle>
            </Cifra>
            <Cifra etiqueta={t('resumen.asistencias')}>
              {r.clases.asistieron}
              <Detalle>{t('resumen.noShows', { count: r.clases.no_shows })}</Detalle>
            </Cifra>
            <Cifra etiqueta={t('resumen.activos')}>
              {r.planes.activos}
              <Detalle>{t('resumen.vencieron', { count: r.planes.vencieron })}</Detalle>
            </Cifra>
          </div>

          <div className="flex flex-col gap-2 rounded-2xl border bg-card p-4">
            <h3 className="text-sm font-semibold text-muted-foreground">{t('resumen.hoyTitulo')}</h3>
            <Link
              to={`${rutasAdmin.atletas(gym.slug)}?filtro=por_vencer`}
              className="flex items-center justify-between gap-3 py-1 text-sm"
            >
              <span>{t('resumen.porVencer')}</span>
              <span className="flex items-center gap-1 font-semibold">
                {r.planes.por_vencer}
                <ChevronRight aria-hidden className="size-4 text-muted-foreground" />
              </span>
            </Link>
            <Link
              to={`${rutasAdmin.atletas(gym.slug)}?filtro=sin_venir`}
              className="flex items-center justify-between gap-3 py-1 text-sm"
            >
              <span>{t('resumen.sinVenir')}</span>
              <span className="flex items-center gap-1 font-semibold">
                {r.sin_venir}
                <ChevronRight aria-hidden className="size-4 text-muted-foreground" />
              </span>
            </Link>
          </div>

          <div className="flex flex-col gap-3 rounded-2xl border bg-card p-4">
            <h3 className="text-sm font-semibold text-muted-foreground">{t('resumen.porClase')}</h3>
            {r.por_clase.length === 0 && <p className="text-sm text-muted-foreground">{t('resumen.sinClases')}</p>}
            <ul className="flex flex-col gap-3">
              {r.por_clase.map((c) => {
                const p = porcentaje(c.ocupados, c.cupos)
                return (
                  <li key={`${c.hora}-${c.tipo}`} className="flex flex-col gap-1 text-sm">
                    <span className="flex justify-between gap-3">
                      <span className="font-semibold">
                        {formatearHoraDelDia(c.hora)} · {c.tipo}
                      </span>
                      <span className="text-muted-foreground">{p}%</span>
                    </span>
                    <span className="h-2 overflow-hidden rounded-full bg-muted" aria-hidden>
                      <span className="block h-full rounded-full bg-primary" style={{ width: `${p}%` }} />
                    </span>
                    <span className="text-xs text-muted-foreground">
                      {t('resumen.ocupados', { ocupados: c.ocupados, cupos: c.cupos, count: c.clases })}
                    </span>
                  </li>
                )
              })}
            </ul>
          </div>
        </>
      )}
    </section>
  )
}

function Cifra({ etiqueta, children }: { etiqueta: string; children: ReactNode }) {
  return (
    <div className="flex flex-col gap-1 rounded-2xl border bg-card p-4">
      <span className="text-xs font-semibold text-muted-foreground uppercase">{etiqueta}</span>
      <span className="flex flex-col text-2xl font-bold">{children}</span>
    </div>
  )
}

function Detalle({ children }: { children: ReactNode }) {
  return <span className="text-xs font-normal text-muted-foreground">{children}</span>
}
