import { AlertTriangle, CircleCheck, Clock, CreditCard, Snowflake } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'

import { buttonVariants } from '@/components/ui/button'
import { formatearDia } from '@/i18n/formato'
import { cn } from '@/lib/utils'
import { useGym } from '@/rutas/contexto-gym'
import { rutasAtleta } from '@/rutas/rutas'

import type { MiPlan } from './mi-plan'

/**
 * El plan del atleta de un vistazo (F2-05): activo, por vencer, congelado,
 * vencido o sin plan, y el pago en revisión. En Inicio lleva el botón a la pantalla de
 * pagos; en esa pantalla, `detalle` agrega las fechas y las clases.
 */
export function TarjetaMiPlan({ plan, detalle = false }: { plan: MiPlan; detalle?: boolean }) {
  const { t } = useTranslation()
  const { slug } = useGym()
  const { actual, programada, ultimaVencida, situacion, diasRestantes, congelamiento, pagoPendiente } = plan

  const tono = {
    activa: 'border-border',
    por_vencer: 'border-alerta',
    congelada: 'border-info',
    vencida: 'border-destructive',
    sin_plan: 'border-border',
  }[situacion]
  const Icono = { activa: CircleCheck, por_vencer: Clock, congelada: Snowflake, vencida: AlertTriangle, sin_plan: CreditCard }[situacion]
  const colorIcono = {
    activa: 'text-exito',
    por_vencer: 'text-alerta',
    congelada: 'text-info',
    vencida: 'text-destructive',
    sin_plan: 'text-muted-foreground',
  }[situacion]

  const titulo =
    situacion === 'sin_plan'
      ? t('miPlan.sinPlanTitulo')
      : situacion === 'vencida'
        ? t('miPlan.vencidaTitulo')
        : (actual?.plan_nombre ?? '')
  const texto =
    situacion === 'activa' && actual
      ? t('miPlan.activa', { fecha: formatearDia(actual.fin) })
      : situacion === 'por_vencer' && actual
        ? diasRestantes === 1
          ? t('miPlan.venceHoy')
          : t('miPlan.porVencer', { count: diasRestantes ?? 0, fecha: formatearDia(actual.fin) })
        : situacion === 'congelada' && actual && congelamiento
          ? t('miPlan.congelada', { hasta: formatearDia(congelamiento.fin), fecha: formatearDia(actual.fin) })
          : situacion === 'vencida' && ultimaVencida
          ? t('miPlan.vencida', { plan: ultimaVencida.plan_nombre, fecha: formatearDia(ultimaVencida.fin) })
          : t('miPlan.sinPlan')

  const pideReportar = !pagoPendiente && situacion !== 'activa' && situacion !== 'congelada'

  return (
    <section className={cn('flex flex-col gap-3 rounded-2xl border bg-card p-5', tono)}>
      <div className="flex items-start gap-3">
        <Icono className={cn('mt-0.5 size-6 shrink-0', colorIcono)} aria-hidden />
        <div className="flex flex-col gap-0.5">
          <h2 className="titulo text-xl">{titulo}</h2>
          <p className="text-sm text-muted-foreground">{texto}</p>
          {detalle && actual && (
            <p className="text-sm text-muted-foreground">
              {t('miPlan.desde', { fecha: formatearDia(actual.inicio) })}
              {actual.clases_restantes !== null &&
                ` · ${t('miPlan.clasesRestantes', { count: actual.clases_restantes })}`}
            </p>
          )}
          {congelamiento && situacion !== 'congelada' && (
            <p className="text-sm text-info">
              {t('miPlan.congelamientoProgramado', {
                inicio: formatearDia(congelamiento.inicio),
                fin: formatearDia(congelamiento.fin),
              })}
            </p>
          )}
          {programada && (
            <p className="text-sm text-exito">
              {t('miPlan.programada', { plan: programada.plan_nombre, fecha: formatearDia(programada.inicio) })}
            </p>
          )}
        </div>
      </div>

      {pagoPendiente && (
        <p className="flex gap-2 rounded-xl border border-alerta px-3 py-2.5 text-sm">
          <Clock className="mt-0.5 size-4 shrink-0 text-alerta" aria-hidden />
          {t('miPlan.enRevision')}
        </p>
      )}

      {!detalle && (
        <Link
          to={rutasAtleta.pagos(slug)}
          className={buttonVariants({
            variant: pideReportar ? 'default' : 'outline',
            className: 'h-11 rounded-xl font-bold',
          })}
        >
          <CreditCard aria-hidden />
          {t(pideReportar ? 'miPlan.reportar' : 'miPlan.verPagos')}
        </Link>
      )}
    </section>
  )
}
