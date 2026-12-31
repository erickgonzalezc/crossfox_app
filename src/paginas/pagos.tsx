import { Image as IconoImagen, Upload } from 'lucide-react'
import { useEffect, useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'

import { Aviso, BotonPrincipal, Campo } from '@/components/formulario'
import { Button } from '@/components/ui/button'
import { fechaHoy, formatearDia, formatearMonto } from '@/i18n/formato'
import { supabase } from '@/lib/supabase'
import { cn } from '@/lib/utils'
import { prepararComprobante, subirComprobante, urlComprobante } from '@/pagos/comprobante'
import { useMiPlan, type PagoPropio } from '@/pagos/mi-plan'
import { TarjetaMiPlan } from '@/pagos/tarjeta-mi-plan'
import { useMembresia } from '@/sesion/contexto-membresia'

type Metodo = 'sinpe' | 'transferencia' | 'tarjeta'
const METODOS: Metodo[] = ['sinpe', 'transferencia', 'tarjeta']
/** Igual que reportar_pago(): un pago de hasta 60 días atrás. */
const DIAS_ATRAS = 60

type PlanOferta = { id: string; nombre: string; precio: number; moneda: 'CRC' | 'USD' }

/**
 * /{gym}/payments (F2-05, F2-09): el atleta ve su plan, reporta su pago con la
 * foto del comprobante y ve el historial de sus pagos.
 */
export function Pagos() {
  const { t } = useTranslation()
  const [recargas, setRecargas] = useState(0)
  const { cargando, error, plan } = useMiPlan(recargas)

  if (cargando) return <div className="h-96" aria-busy="true" />
  if (error || !plan) return <Aviso tipo="error">{t('miPlan.errorCargar')}</Aviso>

  return (
    <div className="mx-auto flex w-full max-w-md flex-col gap-5">
      <h1 className="titulo text-[34px]">{t('pantallas.pagos')}</h1>
      <TarjetaMiPlan plan={plan} detalle />
      {!plan.pagoPendiente && <ReportarPago alReportar={() => setRecargas((r) => r + 1)} />}
      <MisPagos pagos={plan.pagos} />
    </div>
  )
}

function ReportarPago({ alReportar }: { alReportar: () => void }) {
  const { t } = useTranslation()
  const { gymId, id: miembroId } = useMembresia()
  const [hoy] = useState(fechaHoy)
  const [planes, setPlanes] = useState<PlanOferta[] | null>(null)
  const [planId, setPlanId] = useState('')
  const [monto, setMonto] = useState('')
  const [fecha, setFecha] = useState(hoy)
  const [metodo, setMetodo] = useState<Metodo>('sinpe')
  const [archivo, setArchivo] = useState<File | null>(null)
  const [vista, setVista] = useState<string | null>(null)
  const [periodo, setPeriodo] = useState<{ clave: string; inicio: string; fin: string } | null>(null)
  const [ocupado, setOcupado] = useState(false)
  const [aviso, setAviso] = useState<'pendiente' | 'imagen' | 'error' | null>(null)
  const plan = planes?.find((p) => p.id === planId)

  // El atleta solo ve los planes activos (RLS de F2-01).
  useEffect(() => {
    let vigente = true
    supabase
      .from('planes')
      .select('id, nombre, precio, moneda')
      .eq('gym_id', gymId)
      .eq('activo', true)
      .order('nombre')
      .then(({ data }) => {
        if (!vigente) return
        const lista = (data ?? []).map((p) => ({ ...p, moneda: p.moneda as PlanOferta['moneda'] }))
        setPlanes(lista)
        if (lista[0]) {
          setPlanId(lista[0].id)
          setMonto(String(lista[0].precio))
        }
      })
    return () => {
      vigente = false
    }
  }, [gymId])

  // Qué periodo cubriría: lo calcula la base con las reglas de renovación.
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

  // La vista previa del comprobante se libera al cambiarlo o al salir.
  useEffect(() => () => {
    if (vista) URL.revokeObjectURL(vista)
  }, [vista])

  function elegirArchivo(nuevo: File | null) {
    setArchivo(nuevo)
    setVista(nuevo ? URL.createObjectURL(nuevo) : null)
  }

  function elegirPlan(id: string) {
    setPlanId(id)
    const elegido = planes?.find((p) => p.id === id)
    if (elegido) setMonto(String(elegido.precio))
  }

  async function reportar(evento: FormEvent) {
    evento.preventDefault()
    if (!archivo) return
    setOcupado(true)
    setAviso(null)

    let ruta: string
    try {
      ruta = await subirComprobante(gymId, miembroId, await prepararComprobante(archivo))
    } catch {
      setOcupado(false)
      setAviso('imagen')
      return
    }

    const { error } = await supabase.rpc('reportar_pago', {
      p_gym_id: gymId,
      p_plan_id: planId,
      p_monto: Number(monto),
      p_fecha_pago: fecha,
      p_metodo: metodo,
      p_comprobante_path: ruta,
    })
    setOcupado(false)
    if (error) {
      setAviso(error.code === '23505' ? 'pendiente' : 'error')
      return
    }
    alReportar()
  }

  if (planes === null) return <div className="h-48" aria-busy="true" />
  if (planes.length === 0) {
    return <p className="rounded-2xl border bg-card p-5 text-sm text-muted-foreground">{t('pagos.sinPlanes')}</p>
  }

  return (
    <section className="flex flex-col gap-4 rounded-2xl border bg-card p-5">
      <div className="flex flex-col gap-1">
        <h2 className="titulo text-2xl">{t('pagos.reportarTitulo')}</h2>
        <p className="text-sm text-muted-foreground">{t('pagos.reportarDetalle')}</p>
      </div>

      <form onSubmit={reportar} className="flex flex-col gap-4">
        <label className="flex flex-col gap-1.5 text-sm font-semibold">
          {t('pagos.plan')}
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
              etiqueta={t('pagos.monto', { moneda: plan?.moneda === 'USD' ? '$' : '₡' })}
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
              etiqueta={t('pagos.fecha')}
              type="date"
              required
              min={sumarDiasIso(hoy, -DIAS_ATRAS)}
              max={hoy}
              value={fecha}
              onChange={(e) => setFecha(e.target.value)}
            />
          </div>
        </div>

        <fieldset className="flex flex-col gap-2">
          <legend className="mb-1.5 text-sm font-semibold">{t('pagos.metodo')}</legend>
          <div className="flex flex-wrap gap-2">
            {METODOS.map((m) => (
              <button
                key={m}
                type="button"
                aria-pressed={metodo === m}
                onClick={() => setMetodo(m)}
                className={cn(
                  'h-10 rounded-full border px-4 text-sm',
                  metodo === m ? 'border-primary bg-primary text-primary-foreground' : 'text-muted-foreground',
                )}
              >
                {t(`pagos.metodos.${m}`)}
              </button>
            ))}
          </div>
          <p className="text-xs text-muted-foreground">{t('pagos.efectivoAyuda')}</p>
        </fieldset>

        <div className="flex flex-col gap-2">
          <span className="text-sm font-semibold">{t('pagos.comprobante')}</span>
          <label
            className={cn(
              'flex cursor-pointer items-center justify-center gap-2 rounded-xl border border-dashed p-4 text-sm',
              'focus-within:ring-3 focus-within:ring-ring/40 hover:bg-elevada',
            )}
          >
            <Upload className="size-5" aria-hidden />
            {t(archivo ? 'pagos.cambiarComprobante' : 'pagos.elegirComprobante')}
            <input
              type="file"
              accept="image/*"
              required
              className="sr-only"
              onChange={(e) => elegirArchivo(e.target.files?.[0] ?? null)}
            />
          </label>
          {archivo && vista && (
            <img
              src={vista}
              alt={t('pagos.vistaComprobante')}
              className="max-h-64 w-full rounded-xl border object-contain"
            />
          )}
        </div>

        {periodo?.clave === `${planId}:${fecha}` && (
          <p className="rounded-xl border px-3 py-2.5 text-sm">
            {t('pagos.periodo', { inicio: formatearDia(periodo.inicio), fin: formatearDia(periodo.fin) })}
          </p>
        )}

        {aviso === 'pendiente' && <Aviso tipo="error">{t('pagos.yaPendiente')}</Aviso>}
        {aviso === 'imagen' && <Aviso tipo="error">{t('pagos.errorImagen')}</Aviso>}
        {aviso === 'error' && <Aviso tipo="error">{t('pagos.error')}</Aviso>}

        <BotonPrincipal type="submit" disabled={!archivo || !planId} ocupado={ocupado} textoOcupado={t('auth.enviando')}>
          {t('pagos.enviar')}
        </BotonPrincipal>
      </form>
    </section>
  )
}

/** "2027-01-28" ± días. */
function sumarDiasIso(fecha: string, dias: number): string {
  const [a, m, d] = fecha.split('-').map(Number)
  return new Date(Date.UTC(a, m - 1, d + dias)).toISOString().slice(0, 10)
}

function MisPagos({ pagos }: { pagos: PagoPropio[] }) {
  const { t } = useTranslation()
  if (pagos.length === 0) return null

  return (
    <section className="flex flex-col gap-3 rounded-2xl border bg-card p-5">
      <h2 className="titulo text-2xl">{t('pagos.historialTitulo')}</h2>
      <ul className="flex flex-col divide-y">
        {pagos.map((p) => (
          <FilaPago key={p.id} pago={p} />
        ))}
      </ul>
    </section>
  )
}

function FilaPago({ pago }: { pago: PagoPropio }) {
  const { t } = useTranslation()
  const [abriendo, setAbriendo] = useState(false)
  const color = { pendiente: 'text-alerta', aprobado: 'text-exito', rechazado: 'text-destructive' }[pago.estado]

  async function verComprobante() {
    if (!pago.comprobante_path) return
    setAbriendo(true)
    const url = await urlComprobante(pago.comprobante_path)
    setAbriendo(false)
    if (url) window.open(url, '_blank', 'noopener')
  }

  return (
    <li className="flex flex-col gap-1 py-3 text-sm">
      <div className="flex flex-wrap items-baseline justify-between gap-2">
        <span className="font-semibold">
          {formatearMonto(pago.monto, pago.moneda)}
          {pago.plan && <span className="font-normal text-muted-foreground"> · {pago.plan}</span>}
        </span>
        <span className={cn('font-semibold', color)}>{t(`pagos.estados.${pago.estado}`)}</span>
      </div>
      <span className="text-muted-foreground">
        {formatearDia(pago.fecha_pago)} · {t(`pagos.metodos.${pago.metodo as Metodo | 'efectivo'}`)}
      </span>
      {pago.estado === 'rechazado' && pago.motivo_rechazo && (
        <span className="text-destructive">{t('pagos.motivo', { motivo: pago.motivo_rechazo })}</span>
      )}
      {pago.comprobante_path && (
        <Button
          variant="ghost"
          className="h-9 self-start rounded-xl px-2"
          disabled={abriendo}
          onClick={() => void verComprobante()}
        >
          <IconoImagen aria-hidden />
          {t('pagos.verComprobante')}
        </Button>
      )}
    </li>
  )
}
