import { useEffect, useRef, useState, type PointerEvent } from 'react'
import { useTranslation } from 'react-i18next'

import { formatearDia } from '@/i18n/formato'

export type Punto = { fecha: string; valor: number }

const ALTO = 200
const MARGEN = { arriba: 22, derecha: 14, abajo: 26, izquierda: 48 }
const dia = (fecha: string) => Date.parse(`${fecha}T12:00:00`)

/**
 * F7-04: la evolución de un movimiento. Una sola serie (sin leyenda), en el
 * color del gym: línea de 2 px, puntos con un anillo del color de la tarjeta,
 * cuadrícula discreta y la etiqueta solo en el récord. Al tocar o pasar el
 * cursor, una guía vertical y el detalle del punto más cercano. La lista de
 * marcas debajo es la vista en tabla.
 */
export function GraficoProgreso({
  puntos,
  formatear,
  record,
}: {
  /** Ordenados por fecha. */
  puntos: Punto[]
  formatear: (valor: number) => string
  /** El índice del récord, para etiquetarlo. */
  record: number
}) {
  const { t } = useTranslation()
  const caja = useRef<HTMLDivElement>(null)
  const [ancho, setAncho] = useState(320)
  const [activo, setActivo] = useState<number | null>(null)

  useEffect(() => {
    const el = caja.current
    if (!el) return
    const medir = () => setAncho(Math.max(240, el.clientWidth))
    medir()
    const observador = new ResizeObserver(medir)
    observador.observe(el)
    return () => observador.disconnect()
  }, [])

  const valores = puntos.map((p) => p.valor)
  const minimo = Math.min(...valores)
  const maximo = Math.max(...valores)
  const holgura = (maximo - minimo || Math.abs(maximo) || 1) * 0.15
  const yMin = Math.max(0, minimo - holgura)
  const yMax = maximo + holgura
  const tiempos = puntos.map((p) => dia(p.fecha))
  const tMin = Math.min(...tiempos)
  const tMax = Math.max(...tiempos)
  const anchoUtil = ancho - MARGEN.izquierda - MARGEN.derecha
  const altoUtil = ALTO - MARGEN.arriba - MARGEN.abajo
  const x = (fecha: string) =>
    MARGEN.izquierda + (tMax === tMin ? anchoUtil / 2 : ((dia(fecha) - tMin) / (tMax - tMin)) * anchoUtil)
  const y = (valor: number) => MARGEN.arriba + (1 - (valor - yMin) / (yMax - yMin)) * altoUtil
  const lineas = [0, 0.5, 1].map((f) => yMin + f * (yMax - yMin))
  const camino = puntos.map((p, i) => `${i ? 'L' : 'M'}${x(p.fecha).toFixed(1)},${y(p.valor).toFixed(1)}`).join(' ')

  const mover = (e: PointerEvent<SVGRectElement>) => {
    const borde = e.currentTarget.getBoundingClientRect()
    const px = e.clientX - borde.left + MARGEN.izquierda
    let cerca = 0
    puntos.forEach((p, i) => {
      if (Math.abs(x(p.fecha) - px) < Math.abs(x(puntos[cerca].fecha) - px)) cerca = i
    })
    setActivo(cerca)
  }

  const punto = activo === null ? null : puntos[activo]
  const etiquetaRecord = puntos[record]

  return (
    <div ref={caja} className="relative w-full">
      <svg
        width={ancho}
        height={ALTO}
        role="img"
        aria-label={t('records.graficoAria', { n: puntos.length })}
        className="block overflow-visible"
      >
        {lineas.map((v) => (
          <g key={v}>
            <line
              x1={MARGEN.izquierda}
              x2={ancho - MARGEN.derecha}
              y1={y(v)}
              y2={y(v)}
              stroke="var(--border)"
              strokeWidth={1}
            />
            <text
              x={MARGEN.izquierda - 8}
              y={y(v)}
              textAnchor="end"
              dominantBaseline="middle"
              className="fill-muted-foreground text-[11px]"
            >
              {formatear(v)}
            </text>
          </g>
        ))}
        <text x={MARGEN.izquierda} y={ALTO - 6} className="fill-muted-foreground text-[11px]">
          {formatearDia(puntos[0].fecha)}
        </text>
        {puntos.length > 1 && (
          <text x={ancho - MARGEN.derecha} y={ALTO - 6} textAnchor="end" className="fill-muted-foreground text-[11px]">
            {formatearDia(puntos[puntos.length - 1].fecha)}
          </text>
        )}

        {puntos.length > 1 && (
          <path d={camino} fill="none" stroke="var(--primary)" strokeWidth={2} strokeLinejoin="round" strokeLinecap="round" />
        )}
        {punto && (
          <line
            x1={x(punto.fecha)}
            x2={x(punto.fecha)}
            y1={MARGEN.arriba}
            y2={ALTO - MARGEN.abajo}
            stroke="var(--muted-foreground)"
            strokeWidth={1}
            strokeDasharray="3 3"
          />
        )}
        {puntos.map((p, i) => (
          <circle
            key={`${p.fecha}-${i}`}
            cx={x(p.fecha)}
            cy={y(p.valor)}
            r={i === activo ? 6 : 4}
            fill="var(--primary)"
            stroke="var(--card)"
            strokeWidth={2}
          />
        ))}
        {etiquetaRecord && (
          <text
            x={x(etiquetaRecord.fecha)}
            y={y(etiquetaRecord.valor) - 10}
            textAnchor={x(etiquetaRecord.fecha) > ancho - 60 ? 'end' : x(etiquetaRecord.fecha) < 90 ? 'start' : 'middle'}
            className="fill-foreground text-[12px] font-semibold"
          >
            {t('records.pr')} {formatear(etiquetaRecord.valor)}
          </text>
        )}

        {/* Zona de toque más grande que los puntos. */}
        <rect
          x={MARGEN.izquierda}
          y={0}
          width={anchoUtil}
          height={ALTO}
          fill="transparent"
          onPointerMove={mover}
          onPointerDown={mover}
          onPointerLeave={() => setActivo(null)}
        />
      </svg>

      {punto && (
        <div
          role="status"
          className="pointer-events-none absolute top-0 rounded-lg border bg-background px-2 py-1 text-xs shadow"
          style={{
            left: Math.min(Math.max(x(punto.fecha) - 60, 0), ancho - 120),
            width: 120,
          }}
        >
          <div className="text-muted-foreground">{formatearDia(punto.fecha)}</div>
          <div className="font-semibold">{formatear(punto.valor)}</div>
        </div>
      )}
    </div>
  )
}
