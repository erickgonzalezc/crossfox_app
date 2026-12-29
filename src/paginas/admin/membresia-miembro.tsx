import { Banknote, CalendarPlus } from 'lucide-react'
import { useEffect, useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'

import { Aviso, Campo } from '@/components/formulario'
import { Button } from '@/components/ui/button'
import { fechaHoy, formatearDia, formatearMonto } from '@/i18n/formato'
import { supabase } from '@/lib/supabase'
import { cn } from '@/lib/utils'

import type { MembresiaFila, PlanActivo } from './membresias-del-gym'

/**
 * La membresía de un miembro en su fila de Equipo, y el formulario para
 * asignarle un plan: elegir el plan y la fecha de inicio (la que propone la
 * base según las reglas de renovación), y listo.
 */
export function MembresiaMiembro({
  miembroId,
  inactivo,
  membresias,
  planes,
  alCambiar,
}: {
  miembroId: string
  inactivo: boolean
  membresias: MembresiaFila[]
  planes: PlanActivo[]
  alCambiar: () => void
}) {
  const { t } = useTranslation()
  const [abierto, setAbierto] = useState<'asignar' | 'efectivo' | null>(null)
  const [hoy] = useState(fechaHoy)

  const propias = membresias.filter((m) => m.miembro_id === miembroId)
  const actual = propias.find((m) => m.inicio <= hoy && hoy <= m.fin)
  const programadas = propias.filter((m) => m.inicio > hoy)
  const ultima = propias.filter((m) => m.fin < hoy).at(-1)

  async function cancelar(id: string) {
    if (!window.confirm(t('membresia.confirmarCancelar'))) return
    const { error } = await supabase.rpc('cancelar_membresia', { p_membresia_id: id })
    if (!error) alCambiar()
  }

  return (
    <div className="flex flex-col gap-2 rounded-xl bg-background/60 px-3 py-2.5 text-sm">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <span className="flex flex-col">
          {actual ? (
            <span>
              <span className="font-semibold">{actual.plan_nombre}</span>
              <span className="text-muted-foreground">
                {' · '}
                {t('membresia.hasta', { fecha: formatearDia(actual.fin) })}
              </span>
            </span>
          ) : (
            <span className={cn(ultima ? 'text-destructive' : 'text-muted-foreground')}>
              {ultima ? t('membresia.vencio', { fecha: formatearDia(ultima.fin) }) : t('membresia.sinPlan')}
            </span>
          )}
          {programadas.map((m) => (
            <span key={m.id} className="text-muted-foreground">
              {t('membresia.programada', { plan: m.plan_nombre, fecha: formatearDia(m.inicio) })}{' '}
              <button type="button" className="underline" onClick={() => void cancelar(m.id)}>
                {t('membresia.cancelar')}
              </button>
            </span>
          ))}
        </span>
        {!inactivo && !abierto && (
          <span className="flex flex-wrap gap-2">
            <Button variant="outline" className="h-9 rounded-full" onClick={() => setAbierto('efectivo')}>
              <Banknote aria-hidden />
              {t('membresia.efectivo')}
            </Button>
            <Button variant="outline" className="h-9 rounded-full" onClick={() => setAbierto('asignar')}>
              <CalendarPlus aria-hidden />
              {t(actual ? 'membresia.renovar' : 'membresia.asignar')}
            </Button>
          </span>
        )}
      </div>

      {abierto === 'asignar' && (
        <FormularioAsignar
          miembroId={miembroId}
          planes={planes}
          alTerminar={(cambio) => {
            setAbierto(null)
            if (cambio) alCambiar()
          }}
        />
      )}
      {abierto === 'efectivo' && (
        <FormularioEfectivo
          miembroId={miembroId}
          planes={planes}
          alTerminar={(cambio) => {
            setAbierto(null)
            if (cambio) alCambiar()
          }}
        />
      )}
    </div>
  )
}

function FormularioAsignar({
  miembroId,
  planes,
  alTerminar,
}: {
  miembroId: string
  planes: PlanActivo[]
  alTerminar: (cambio: boolean) => void
}) {
  const { t } = useTranslation()
  const [planId, setPlanId] = useState(planes[0]?.id ?? '')
  const [inicio, setInicio] = useState('')
  const [ocupado, setOcupado] = useState(false)
  const [aviso, setAviso] = useState<'traslape' | 'error' | null>(null)
  const plan = planes.find((p) => p.id === planId)

  // La fecha que propone la base: hoy, o el día después de la membresía actual.
  useEffect(() => {
    let vigente = true
    supabase
      .rpc('inicio_sugerido', { p_miembro_id: miembroId })
      .then(({ data }) => vigente && data && setInicio((actual) => actual || data))
    return () => {
      vigente = false
    }
  }, [miembroId])

  // Hasta cuándo duraría: lo calcula la base con la misma regla que al asignar
  // (meses con día de corte, que hereda la renovación).
  const [fin, setFin] = useState<{ clave: string; fecha: string } | null>(null)
  useEffect(() => {
    if (!planId || !inicio) return
    let vigente = true
    supabase
      .rpc('fin_sugerido', { p_miembro_id: miembroId, p_plan_id: planId, p_inicio: inicio })
      .then(({ data }) => vigente && data && setFin({ clave: `${planId}:${inicio}`, fecha: data }))
    return () => {
      vigente = false
    }
  }, [miembroId, planId, inicio])

  async function asignar(evento: FormEvent) {
    evento.preventDefault()
    setOcupado(true)
    setAviso(null)
    const { error } = await supabase.rpc('asignar_plan', {
      p_miembro_id: miembroId,
      p_plan_id: planId,
      p_inicio: inicio || undefined,
    })
    setOcupado(false)
    if (error) {
      setAviso(error.code === '23P01' ? 'traslape' : 'error')
      return
    }
    alTerminar(true)
  }

  if (planes.length === 0) {
    return (
      <p className="text-muted-foreground">
        {t('membresia.sinPlanes')}{' '}
        <button type="button" className="underline" onClick={() => alTerminar(false)}>
          {t('membresia.cerrar')}
        </button>
      </p>
    )
  }

  return (
    <form onSubmit={asignar} className="flex flex-col gap-3">
      <div className="flex flex-col gap-3 sm:flex-row">
        <label className="flex flex-1 flex-col gap-1.5 text-sm font-semibold">
          {t('membresia.plan')}
          <select
            value={planId}
            onChange={(e) => setPlanId(e.target.value)}
            className="h-11 rounded-[10px] border bg-background px-3 text-[15px] font-normal"
          >
            {planes.map((p) => (
              <option key={p.id} value={p.id}>
                {p.nombre} · {formatearMonto(p.precio, p.moneda)}
              </option>
            ))}
          </select>
        </label>
        <div className="sm:w-48">
          <Campo
            etiqueta={t('membresia.inicio')}
            type="date"
            required
            value={inicio}
            onChange={(e) => setInicio(e.target.value)}
          />
        </div>
      </div>
      {plan && fin?.clave === `${planId}:${inicio}` && (
        <p className="text-muted-foreground">
          {t('membresia.periodo', { inicio: formatearDia(inicio), fin: formatearDia(fin.fecha) })}
        </p>
      )}
      {aviso === 'traslape' && <Aviso tipo="error">{t('membresia.traslape')}</Aviso>}
      {aviso === 'error' && <Aviso tipo="error">{t('membresia.error')}</Aviso>}
      <div className="flex flex-wrap gap-2">
        <Button type="submit" className="h-10 rounded-xl font-bold" disabled={ocupado || !planId || !inicio}>
          {t(ocupado ? 'auth.enviando' : 'membresia.confirmar')}
        </Button>
        <Button type="button" variant="ghost" className="h-10 rounded-xl" onClick={() => alTerminar(false)}>
          {t('membresia.cerrar')}
        </Button>
      </div>
    </form>
  )
}

/**
 * Pago en efectivo (decisión del dueño del gym, 2026-12-28): el admin lo
 * registra, queda aprobado y renueva la membresía en el mismo paso, con la
 * fecha de inicio de las reglas de renovación según el día del pago.
 */
function FormularioEfectivo({
  miembroId,
  planes,
  alTerminar,
}: {
  miembroId: string
  planes: PlanActivo[]
  alTerminar: (cambio: boolean) => void
}) {
  const { t } = useTranslation()
  const [hoy] = useState(fechaHoy)
  const [planId, setPlanId] = useState(planes[0]?.id ?? '')
  const [monto, setMonto] = useState(planes[0] ? String(planes[0].precio) : '')
  const [fecha, setFecha] = useState(hoy)
  const [periodo, setPeriodo] = useState<{ clave: string; inicio: string; fin: string } | null>(null)
  const [ocupado, setOcupado] = useState(false)
  const [aviso, setAviso] = useState<'traslape' | 'error' | null>(null)
  const plan = planes.find((p) => p.id === planId)

  useEffect(() => {
    if (!planId || !fecha) return
    let vigente = true
    supabase
      .rpc('periodo_de_pago', { p_miembro_id: miembroId, p_plan_id: planId, p_fecha: fecha })
      .then(({ data }) => {
        const fila = data?.[0]
        if (vigente && fila) setPeriodo({ clave: `${planId}:${fecha}`, ...fila })
      })
    return () => {
      vigente = false
    }
  }, [miembroId, planId, fecha])

  function elegirPlan(id: string) {
    setPlanId(id)
    const elegido = planes.find((p) => p.id === id)
    if (elegido) setMonto(String(elegido.precio))
  }

  async function registrar(evento: FormEvent) {
    evento.preventDefault()
    setOcupado(true)
    setAviso(null)
    const { error } = await supabase.rpc('registrar_pago_efectivo', {
      p_miembro_id: miembroId,
      p_plan_id: planId,
      p_monto: Number(monto),
      p_fecha_pago: fecha,
    })
    setOcupado(false)
    if (error) {
      setAviso(error.code === '23P01' ? 'traslape' : 'error')
      return
    }
    alTerminar(true)
  }

  if (planes.length === 0) {
    return (
      <p className="text-muted-foreground">
        {t('membresia.sinPlanes')}{' '}
        <button type="button" className="underline" onClick={() => alTerminar(false)}>
          {t('membresia.cerrar')}
        </button>
      </p>
    )
  }

  return (
    <form onSubmit={registrar} className="flex flex-col gap-3">
      <p className="text-muted-foreground">{t('membresia.efectivoAyuda')}</p>
      <label className="flex flex-col gap-1.5 text-sm font-semibold">
        {t('membresia.plan')}
        <select
          value={planId}
          onChange={(e) => elegirPlan(e.target.value)}
          className="h-11 rounded-[10px] border bg-background px-3 text-[15px] font-normal"
        >
          {planes.map((p) => (
            <option key={p.id} value={p.id}>
              {p.nombre} · {formatearMonto(p.precio, p.moneda)}
            </option>
          ))}
        </select>
      </label>
      <div className="flex gap-3">
        <div className="flex-1">
          <Campo
            etiqueta={t('membresia.monto')}
            type="number"
            inputMode="decimal"
            min={1}
            step={plan?.moneda === 'USD' ? 0.01 : 1}
            required
            value={monto}
            onChange={(e) => setMonto(e.target.value)}
          />
        </div>
        <div className="flex-1">
          <Campo
            etiqueta={t('membresia.fechaPago')}
            type="date"
            required
            max={hoy}
            value={fecha}
            onChange={(e) => setFecha(e.target.value)}
          />
        </div>
      </div>
      {periodo?.clave === `${planId}:${fecha}` && (
        <p className="text-muted-foreground">
          {t('membresia.periodo', { inicio: formatearDia(periodo.inicio), fin: formatearDia(periodo.fin) })}
        </p>
      )}
      {aviso === 'traslape' && <Aviso tipo="error">{t('membresia.traslape')}</Aviso>}
      {aviso === 'error' && <Aviso tipo="error">{t('membresia.error')}</Aviso>}
      <div className="flex flex-wrap gap-2">
        <Button type="submit" className="h-10 rounded-xl font-bold" disabled={ocupado || !planId}>
          {t(ocupado ? 'auth.enviando' : 'membresia.registrarEfectivo')}
        </Button>
        <Button type="button" variant="ghost" className="h-10 rounded-xl" onClick={() => alTerminar(false)}>
          {t('membresia.cerrar')}
        </Button>
      </div>
    </form>
  )
}
