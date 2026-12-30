import { Banknote, CalendarPlus, Snowflake } from 'lucide-react'
import { useEffect, useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'

import { Aviso, Campo } from '@/components/formulario'
import { Button } from '@/components/ui/button'
import { fechaHoy, formatearDia, formatearMonto } from '@/i18n/formato'
import { supabase } from '@/lib/supabase'
import { cn } from '@/lib/utils'

import type { DatosMembresias, EstadoMembresia, MembresiaFila, PlanActivo } from './membresias-del-gym'

/**
 * La membresía de un miembro en su fila de Equipo: su estado (F2-08), el
 * formulario para asignarle un plan, el pago en efectivo y el congelamiento
 * por vacaciones o lesión (F2-12).
 */
export function MembresiaMiembro({
  miembroId,
  inactivo,
  datos,
  alCambiar,
}: {
  miembroId: string
  inactivo: boolean
  datos: DatosMembresias
  alCambiar: () => void
}) {
  const { t } = useTranslation()
  const [abierto, setAbierto] = useState<'asignar' | 'efectivo' | 'congelar' | null>(null)
  const [hoy] = useState(fechaHoy)
  const { planes } = datos

  const propias = datos.membresias.filter((m) => m.miembro_id === miembroId)
  const actual = propias.find((m) => m.inicio <= hoy && hoy <= m.fin)
  const programadas = propias.filter((m) => m.inicio > hoy)
  const ultima = propias.filter((m) => m.fin < hoy).at(-1)
  const estado = datos.estados[miembroId]
  const congelamientos = datos.congelamientos.filter((c) => c.miembro_id === miembroId)

  async function cancelar(id: string) {
    if (!window.confirm(t('membresia.confirmarCancelar'))) return
    const { error } = await supabase.rpc('cancelar_membresia', { p_membresia_id: id })
    if (!error) alCambiar()
  }

  async function anular(id: string) {
    if (!window.confirm(t('congelar.confirmarAnular'))) return
    const { error } = await supabase.rpc('anular_congelamiento', { p_congelamiento_id: id })
    if (!error) alCambiar()
  }

  const terminar = (cambio: boolean) => {
    setAbierto(null)
    if (cambio) alCambiar()
  }

  return (
    <div className="flex flex-col gap-2 rounded-xl bg-background/60 px-3 py-2.5 text-sm">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <span className="flex flex-col gap-0.5">
          {estado && <ChipEstado estado={estado} />}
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
          {congelamientos.map((c) => (
            <span key={c.id} className="text-info">
              {t('congelar.fila', {
                motivo: t(`congelar.motivos.${c.motivo}`),
                inicio: formatearDia(c.inicio),
                fin: formatearDia(c.fin),
              })}
              {c.inicio > hoy && (
                <>
                  {' '}
                  <button type="button" className="underline" onClick={() => void anular(c.id)}>
                    {t('congelar.anular')}
                  </button>
                </>
              )}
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
            {actual && (
              <Button variant="outline" className="h-9 rounded-full" onClick={() => setAbierto('congelar')}>
                <Snowflake aria-hidden />
                {t('congelar.boton')}
              </Button>
            )}
          </span>
        )}
      </div>

      {abierto === 'asignar' && <FormularioAsignar miembroId={miembroId} planes={planes} alTerminar={terminar} />}
      {abierto === 'efectivo' && <FormularioEfectivo miembroId={miembroId} planes={planes} alTerminar={terminar} />}
      {abierto === 'congelar' && actual && (
        <FormularioCongelar miembroId={miembroId} membresia={actual} alTerminar={terminar} />
      )}
    </div>
  )
}

/** El estado calculado por la base, como una etiqueta de color. */
export function ChipEstado({ estado }: { estado: EstadoMembresia }) {
  const { t } = useTranslation()
  const clase = {
    activa: 'border-exito text-exito',
    por_vencer: 'border-alerta text-alerta',
    congelada: 'border-info text-info',
    vencida: 'border-destructive text-destructive',
    sin_plan: 'border-border text-muted-foreground',
  }[estado.estado]
  const texto =
    estado.estado === 'por_vencer'
      ? estado.dias_restantes === 1
        ? t('estadoMembresia.venceHoy')
        : t('estadoMembresia.porVencer', { count: estado.dias_restantes - 1 })
      : estado.estado === 'congelada'
        ? t('estadoMembresia.congelada', { fecha: formatearDia(estado.congelada_hasta) })
        : t(`estadoMembresia.${estado.estado as 'activa' | 'vencida' | 'sin_plan'}`)
  return (
    <span className={cn('w-fit rounded-full border px-2.5 py-0.5 text-xs font-semibold', clase)}>{texto}</span>
  )
}

const MOTIVOS = ['vacaciones', 'lesion'] as const

/**
 * Congelar la membresía (F2-12): los días congelados se suman al final, y
 * las renovaciones ya pagadas se corren lo mismo. Hay un tope de días al año
 * que fija el gym en Planes.
 */
function FormularioCongelar({
  miembroId,
  membresia,
  alTerminar,
}: {
  miembroId: string
  membresia: MembresiaFila
  alTerminar: (cambio: boolean) => void
}) {
  const { t } = useTranslation()
  const [inicio, setInicio] = useState(fechaHoy)
  const [dias, setDias] = useState('7')
  const [motivo, setMotivo] = useState<(typeof MOTIVOS)[number]>('vacaciones')
  const [nota, setNota] = useState('')
  const [disponibles, setDisponibles] = useState<{ fecha: string; dias: number } | null>(null)
  const [ocupado, setOcupado] = useState(false)
  const [aviso, setAviso] = useState<'traslape' | 'tope' | 'error' | null>(null)

  // Cuántos días le quedan para congelar en el año de esa fecha.
  useEffect(() => {
    if (!inicio) return
    let vigente = true
    supabase
      .rpc('dias_congelables', { p_miembro_id: miembroId, p_fecha: inicio })
      .then(({ data }) => vigente && data != null && setDisponibles({ fecha: inicio, dias: data }))
    return () => {
      vigente = false
    }
  }, [miembroId, inicio])

  const quedan = disponibles?.fecha === inicio ? disponibles.dias : null

  async function congelar(evento: FormEvent) {
    evento.preventDefault()
    setOcupado(true)
    setAviso(null)
    const { error } = await supabase.rpc('congelar_membresia', {
      p_membresia_id: membresia.id,
      p_inicio: inicio,
      p_dias: Number(dias),
      p_motivo: motivo,
      p_nota: nota.trim(),
    })
    setOcupado(false)
    if (error) {
      setAviso(error.code === '23P01' ? 'traslape' : error.code === '22023' ? 'tope' : 'error')
      return
    }
    alTerminar(true)
  }

  return (
    <form onSubmit={congelar} className="flex flex-col gap-3">
      <p className="text-muted-foreground">{t('congelar.ayuda')}</p>
      <div className="flex gap-3">
        <div className="flex-1">
          <Campo
            etiqueta={t('congelar.inicio')}
            type="date"
            required
            min={membresia.inicio}
            max={membresia.fin}
            value={inicio}
            onChange={(e) => setInicio(e.target.value)}
          />
        </div>
        <div className="flex-1">
          <Campo
            etiqueta={t('congelar.dias')}
            type="number"
            inputMode="numeric"
            min={1}
            max={quedan ?? 180}
            required
            value={dias}
            onChange={(e) => setDias(e.target.value)}
          />
        </div>
      </div>
      {quedan !== null && (
        <p className={cn(quedan === 0 ? 'text-destructive' : 'text-muted-foreground')}>
          {t('congelar.quedan', { count: quedan, anio: inicio.slice(0, 4) })}
        </p>
      )}
      <label className="flex flex-col gap-1.5 text-sm font-semibold">
        {t('congelar.motivo')}
        <select
          value={motivo}
          onChange={(e) => setMotivo(e.target.value as (typeof MOTIVOS)[number])}
          className="h-11 rounded-[10px] border bg-background px-3 text-[15px] font-normal"
        >
          {MOTIVOS.map((m) => (
            <option key={m} value={m}>
              {t(`congelar.motivos.${m}`)}
            </option>
          ))}
        </select>
      </label>
      <Campo
        etiqueta={t('congelar.nota')}
        maxLength={200}
        value={nota}
        onChange={(e) => setNota(e.target.value)}
      />
      {aviso === 'traslape' && <Aviso tipo="error">{t('congelar.traslape')}</Aviso>}
      {aviso === 'tope' && <Aviso tipo="error">{t('congelar.tope')}</Aviso>}
      {aviso === 'error' && <Aviso tipo="error">{t('congelar.error')}</Aviso>}
      <div className="flex flex-wrap gap-2">
        <Button
          type="submit"
          className="h-10 rounded-xl font-bold"
          disabled={ocupado || !inicio || Number(dias) < 1 || quedan === 0}
        >
          {t(ocupado ? 'auth.enviando' : 'congelar.confirmar')}
        </Button>
        <Button type="button" variant="ghost" className="h-10 rounded-xl" onClick={() => alTerminar(false)}>
          {t('membresia.cerrar')}
        </Button>
      </div>
    </form>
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
  const [sugerido, setSugerido] = useState<{ planId: string; fecha: string } | null>(null)
  const [inicioElegido, setInicioElegido] = useState<string | null>(null)
  const [ocupado, setOcupado] = useState(false)
  const [aviso, setAviso] = useState<'traslape' | 'error' | null>(null)
  const plan = planes.find((p) => p.id === planId)
  // La que eligió el admin, o la que propone la base para el plan elegido.
  const inicio = inicioElegido ?? (sugerido?.planId === planId ? sugerido.fecha : '')

  // La fecha que propone la base: hoy, o el día después de la membresía
  // actual. Un pase (F2-13) empieza hoy aunque la mensualidad haya vencido.
  useEffect(() => {
    if (!planId) return
    let vigente = true
    supabase
      .rpc('inicio_sugerido', { p_miembro_id: miembroId, p_plan_id: planId })
      .then(({ data }) => vigente && data && setSugerido({ planId, fecha: data }))
    return () => {
      vigente = false
    }
  }, [miembroId, planId])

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
            onChange={(e) => setInicioElegido(e.target.value)}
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
