import type { ReactNode } from 'react'
import { useTranslation } from 'react-i18next'

import { cn } from '@/lib/utils'

import { movimientosDe, type Formato, type MovimientoWod, type Wod } from './wod'

/**
 * El WOD como lo lee el atleta y el staff: encabezado con el tipo de clase,
 * el formato y el time cap; luego cada parte que tenga texto, respetando los
 * saltos de línea que escribió el coach. Lo usan el editor (F4-02) y la
 * pantalla del atleta (F4-04). En el editor, `acciones` (Editar, Duplicar...)
 * va junto al título.
 */
export function VistaWod({
  wod,
  paraQuien,
  acciones,
  className,
}: {
  wod: Wod
  paraQuien: string
  acciones?: ReactNode
  className?: string
}) {
  const { t } = useTranslation()

  return (
    <article className={cn('flex flex-col gap-4', className)}>
      <header className="flex flex-col gap-1">
        <span className="text-xs font-semibold tracking-wide text-muted-foreground uppercase">
          {paraQuien} · {t(`wod.formato.${wod.formato as Formato}`)}
          {wod.time_cap_min ? ` · ${t('wod.timeCap', { min: wod.time_cap_min })}` : ''}
          {` · ${t(wod.unidad_peso === 'lb' ? 'wod.pesosEnLb' : 'wod.pesosEnKg')}`}
        </span>
        <div className="flex flex-wrap items-center justify-between gap-x-3 gap-y-2">
          <h3 className="titulo text-2xl">{wod.titulo}</h3>
          {acciones && <div className="flex flex-wrap gap-1.5">{acciones}</div>}
        </div>
      </header>

      <Parte titulo={t('wod.calentamiento')} texto={wod.calentamiento} movimientos={movimientosDe(wod, 'calentamiento')} />
      <Parte titulo={t('wod.fuerzaSkill')} texto={wod.fuerza_skill} movimientos={movimientosDe(wod, 'fuerza')} />
      <Parte titulo={t('wod.elWod')} texto={wod.descripcion} movimientos={movimientosDe(wod, 'wod')} destacada />

      {(wod.rx.trim() || wod.scaled.trim()) && (
        <div className="grid gap-3 sm:grid-cols-2">
          <Parte titulo={t('wod.rx')} texto={wod.rx} recuadro />
          <Parte titulo={t('wod.scaled')} texto={wod.scaled} recuadro />
        </div>
      )}

      <Parte titulo={t('wod.notas')} texto={wod.notas} />
    </article>
  )
}

function Parte({
  titulo,
  texto,
  movimientos = [],
  destacada = false,
  recuadro = false,
}: {
  titulo: string
  texto: string
  /** F4-06: los movimientos del catálogo de esta parte. */
  movimientos?: MovimientoWod[]
  destacada?: boolean
  recuadro?: boolean
}) {
  const { t } = useTranslation()
  if (!texto.trim() && movimientos.length === 0) return null
  return (
    <section
      className={cn(
        'flex flex-col gap-1.5',
        destacada && 'rounded-xl border-l-4 border-primary bg-background p-3',
        recuadro && 'rounded-xl border bg-background p-3',
      )}
    >
      <h4 className="text-xs font-bold tracking-wide text-primary uppercase">{titulo}</h4>
      {texto.trim() && (
        <p className={cn('text-[15px] leading-relaxed whitespace-pre-line', destacada && 'font-semibold')}>{texto}</p>
      )}
      {movimientos.length > 0 && (
        <ul className="flex flex-wrap gap-1.5" aria-label={t('wod.movimientos')}>
          {movimientos.map((m) => (
            <li key={`${m.parte}-${m.orden}`} className="rounded-full border bg-card px-2.5 py-1 text-xs">
              <span className="font-semibold">{m.movimientos?.nombre}</span>
              {m.prescripcion && <span className="text-muted-foreground"> · {m.prescripcion}</span>}
            </li>
          ))}
        </ul>
      )}
    </section>
  )
}
