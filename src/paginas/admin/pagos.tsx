import { Check, Image as IconoImagen, X } from 'lucide-react'
import { useEffect, useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'

import { AreaTexto, Aviso, Campo } from '@/components/formulario'
import { Button, buttonVariants } from '@/components/ui/button'
import { formatearDia, formatearFecha, formatearMonto } from '@/i18n/formato'
import { supabase } from '@/lib/supabase'
import { cn } from '@/lib/utils'
import { urlComprobante } from '@/pagos/comprobante'
import { useGym } from '@/rutas/contexto-gym'
import { rutasAdmin } from '@/rutas/rutas'
import { useMembresia } from '@/sesion/contexto-membresia'

type Estado = 'pendiente' | 'aprobado' | 'rechazado'

type PagoFila = {
  id: string
  miembro_id: string
  plan_id: string
  monto: number
  moneda: 'CRC' | 'USD'
  fecha_pago: string
  metodo: string
  comprobante_path: string | null
  estado: Estado
  motivo_rechazo: string | null
  creado_en: string
  revisado_en: string | null
  miembro: { nombre: string; apellidos: string } | null
  plan: { nombre: string; precio: number } | null
}

const COLUMNAS =
  'id, miembro_id, plan_id, monto, moneda, fecha_pago, metodo, comprobante_path, estado, motivo_rechazo, creado_en, revisado_en, ' +
  'miembro:miembros!pagos_gym_id_miembro_id_fkey(nombre, apellidos), plan:planes!pagos_gym_id_plan_id_fkey(nombre, precio)'

const nombreDe = (p: PagoFila) => `${p.miembro?.nombre ?? ''} ${p.miembro?.apellidos ?? ''}`.trim()

/**
 * /{gym}/admin/payments (F2-07): la bandeja de pagos que reportaron los atletas.
 * Aprobar crea o extiende la membresía (una sola vez aunque se toque dos
 * veces, F2-11); rechazar pide un motivo que el atleta ve. Solo el admin.
 */
export function PagosAdmin() {
  const { t } = useTranslation()
  const { gymId, roles } = useMembresia()
  const [pendientes, setPendientes] = useState<PagoFila[] | null>(null)
  const [revisados, setRevisados] = useState<PagoFila[]>([])
  const [error, setError] = useState(false)
  const [recargas, setRecargas] = useState(0)
  const admin = roles.includes('admin')

  useEffect(() => {
    if (!admin) return
    let vigente = true
    Promise.all([
      supabase.from('pagos').select(COLUMNAS).eq('gym_id', gymId).eq('estado', 'pendiente').order('creado_en'),
      supabase
        .from('pagos')
        .select(COLUMNAS)
        .eq('gym_id', gymId)
        .neq('estado', 'pendiente')
        .order('revisado_en', { ascending: false })
        .limit(15),
    ]).then(([p, r]) => {
      if (!vigente) return
      if (p.error || r.error) {
        setError(true)
        return
      }
      setPendientes(p.data as unknown as PagoFila[])
      setRevisados(r.data as unknown as PagoFila[])
    })
    return () => {
      vigente = false
    }
  }, [admin, gymId, recargas])

  if (!admin) return <Aviso tipo="error">{t('equipo.soloAdmin')}</Aviso>

  return (
    <div className="flex max-w-2xl flex-col gap-6">
      <div className="flex flex-col gap-1">
        <h1 className="titulo text-[34px]">{t('pantallas.pagosAdmin')}</h1>
        <p className="text-sm text-muted-foreground">{t('bandeja.detalle')}</p>
      </div>

      {error && <Aviso tipo="error">{t('bandeja.errorCarga')}</Aviso>}
      {pendientes === null && !error && <div className="h-48" aria-busy="true" />}
      {pendientes && pendientes.length === 0 && (
        <p className="rounded-2xl border bg-card p-5 text-sm text-muted-foreground">{t('bandeja.sinPendientes')}</p>
      )}
      {pendientes && pendientes.length > 0 && (
        <ul className="flex flex-col gap-4">
          {pendientes.map((p) => (
            <TarjetaPendiente key={p.id} pago={p} alRevisar={() => setRecargas((r) => r + 1)} />
          ))}
        </ul>
      )}

      {revisados.length > 0 && (
        <section className="flex flex-col gap-3 rounded-2xl border bg-card p-5">
          <h2 className="titulo text-2xl">{t('bandeja.revisadosTitulo')}</h2>
          <ul className="flex flex-col divide-y">
            {revisados.map((p) => (
              <li key={p.id} className="flex flex-col gap-0.5 py-3 text-sm">
                <div className="flex flex-wrap items-baseline justify-between gap-2">
                  <span className="font-semibold">{nombreDe(p) || t('equipo.sinNombre')}</span>
                  <span className={cn('font-semibold', p.estado === 'aprobado' ? 'text-exito' : 'text-destructive')}>
                    {t(`pagos.estados.${p.estado}`)}
                  </span>
                </div>
                <span className="text-muted-foreground">
                  {formatearMonto(p.monto, p.moneda)} · {p.plan?.nombre} · {t(`pagos.metodos.${metodo(p)}`)} ·{' '}
                  {formatearDia(p.fecha_pago)}
                </span>
                {p.motivo_rechazo && (
                  <span className="text-muted-foreground">{t('pagos.motivo', { motivo: p.motivo_rechazo })}</span>
                )}
              </li>
            ))}
          </ul>
        </section>
      )}
    </div>
  )
}

type Metodo = 'sinpe' | 'transferencia' | 'tarjeta' | 'efectivo'
const metodo = (p: PagoFila) => p.metodo as Metodo

function TarjetaPendiente({ pago, alRevisar }: { pago: PagoFila; alRevisar: () => void }) {
  const { t } = useTranslation()
  const [comprobante, setComprobante] = useState<string | null>(null)
  const [periodo, setPeriodo] = useState<{ inicio: string; fin: string } | null>(null)
  const [inicio, setInicio] = useState('')
  const [fin, setFin] = useState<{ clave: string; fecha: string } | null>(null)
  const [rechazando, setRechazando] = useState(false)
  const [motivo, setMotivo] = useState('')
  const [ocupado, setOcupado] = useState(false)
  const [aviso, setAviso] = useState<'traslape' | 'plan' | 'error' | null>(null)

  // El comprobante (URL firmada que vence en minutos) y el periodo que cubriría.
  useEffect(() => {
    let vigente = true
    if (pago.comprobante_path) {
      void urlComprobante(pago.comprobante_path).then((url) => vigente && setComprobante(url))
    }
    supabase
      .rpc('periodo_de_pago', { p_miembro_id: pago.miembro_id, p_plan_id: pago.plan_id, p_fecha: pago.fecha_pago })
      .then(({ data }) => {
        const fila = data?.[0]
        if (vigente && fila) {
          setPeriodo(fila)
          setInicio((actual) => actual || fila.inicio)
        }
      })
    return () => {
      vigente = false
    }
  }, [pago])

  // Si el admin cambia el inicio, el fin con la misma regla de la base.
  useEffect(() => {
    if (!inicio || !periodo || inicio === periodo.inicio) return
    let vigente = true
    supabase
      .rpc('fin_sugerido', { p_miembro_id: pago.miembro_id, p_plan_id: pago.plan_id, p_inicio: inicio })
      .then(({ data }) => vigente && data && setFin({ clave: inicio, fecha: data }))
    return () => {
      vigente = false
    }
  }, [inicio, periodo, pago])

  const finMostrado = inicio === periodo?.inicio ? periodo.fin : fin?.clave === inicio ? fin.fecha : null
  const montoDistinto = pago.plan && Number(pago.plan.precio) !== Number(pago.monto)

  async function aprobar() {
    setOcupado(true)
    setAviso(null)
    const { error } = await supabase.rpc('aprobar_pago', {
      p_pago_id: pago.id,
      p_inicio: inicio && inicio !== periodo?.inicio ? inicio : undefined,
    })
    setOcupado(false)
    if (error) {
      setAviso(error.code === '23P01' ? 'traslape' : error.code === '22023' ? 'plan' : 'error')
      return
    }
    alRevisar()
  }

  async function rechazar(evento: FormEvent) {
    evento.preventDefault()
    setOcupado(true)
    setAviso(null)
    const { error } = await supabase.rpc('rechazar_pago', { p_pago_id: pago.id, p_motivo: motivo.trim() })
    setOcupado(false)
    if (error) {
      setAviso('error')
      return
    }
    alRevisar()
  }

  return (
    <li className="flex flex-col gap-4 rounded-2xl border border-alerta bg-card p-5">
      <div className="flex flex-wrap items-baseline justify-between gap-x-3 gap-y-1">
        <h2 className="titulo text-xl">{nombreDe(pago) || t('equipo.sinNombre')}</h2>
        <span className="text-lg font-bold">{formatearMonto(pago.monto, pago.moneda)}</span>
      </div>

      <dl className="grid grid-cols-[auto_1fr] gap-x-4 gap-y-1 text-sm">
        <dt className="text-muted-foreground">{t('bandeja.plan')}</dt>
        <dd>
          {pago.plan?.nombre}
          {pago.plan && ` · ${formatearMonto(pago.plan.precio, pago.moneda)}`}
        </dd>
        <dt className="text-muted-foreground">{t('bandeja.pagado')}</dt>
        <dd>
          {formatearDia(pago.fecha_pago)} · {t(`pagos.metodos.${metodo(pago)}`)}
        </dd>
        <dt className="text-muted-foreground">{t('bandeja.reportado')}</dt>
        <dd>{formatearFecha(new Date(pago.creado_en))}</dd>
      </dl>

      {montoDistinto && <p className="text-sm text-alerta">{t('bandeja.montoDistinto')}</p>}

      {comprobante ? (
        <a href={comprobante} target="_blank" rel="noopener noreferrer" className="block">
          <img
            src={comprobante}
            alt={t('bandeja.comprobanteDe', { nombre: nombreDe(pago) })}
            className="max-h-80 w-full rounded-xl border bg-background object-contain"
          />
        </a>
      ) : (
        pago.comprobante_path && (
          <p className="flex items-center gap-2 text-sm text-muted-foreground">
            <IconoImagen className="size-4" aria-hidden />
            {t('bandeja.cargandoComprobante')}
          </p>
        )
      )}

      {!rechazando && (
        <div className="flex flex-col gap-3">
          <div className="sm:w-56">
            <Campo
              etiqueta={t('bandeja.inicio')}
              type="date"
              value={inicio}
              onChange={(e) => setInicio(e.target.value)}
            />
          </div>
          {inicio && finMostrado && (
            <p className="text-sm text-muted-foreground">
              {t('membresia.periodo', { inicio: formatearDia(inicio), fin: formatearDia(finMostrado) })}
            </p>
          )}
        </div>
      )}

      {aviso === 'traslape' && <Aviso tipo="error">{t('membresia.traslape')}</Aviso>}
      {aviso === 'plan' && <Aviso tipo="error">{t('bandeja.noAprobable')}</Aviso>}
      {aviso === 'error' && <Aviso tipo="error">{t('bandeja.error')}</Aviso>}

      {rechazando ? (
        <form onSubmit={rechazar} className="flex flex-col gap-3">
          <AreaTexto
            etiqueta={t('bandeja.motivo')}
            ayuda={t('bandeja.motivoAyuda')}
            required
            minLength={3}
            maxLength={300}
            value={motivo}
            onChange={(e) => setMotivo(e.target.value)}
          />
          <div className="flex flex-wrap gap-2">
            <Button type="submit" variant="destructive" className="h-11 rounded-xl font-bold" disabled={ocupado}>
              <X aria-hidden />
              {t('bandeja.confirmarRechazo')}
            </Button>
            <Button type="button" variant="ghost" className="h-11 rounded-xl" onClick={() => setRechazando(false)}>
              {t('membresia.cerrar')}
            </Button>
          </div>
        </form>
      ) : (
        <div className="flex flex-wrap gap-2">
          {/* Deshabilitado mientras se aprueba; la base además ignora un segundo clic (F2-11). */}
          <Button className="h-11 rounded-xl font-bold" disabled={ocupado || !inicio} onClick={() => void aprobar()}>
            <Check aria-hidden />
            {t(ocupado ? 'auth.enviando' : 'bandeja.aprobar')}
          </Button>
          <Button variant="outline" className="h-11 rounded-xl" disabled={ocupado} onClick={() => setRechazando(true)}>
            <X aria-hidden />
            {t('bandeja.rechazar')}
          </Button>
        </div>
      )}
    </li>
  )
}

/**
 * Aviso de Gestión: cuántos pagos esperan revisión, con el enlace a la bandeja.
 * Sin pendientes, una tarjeta tranquila lo dice (F6-13).
 */
export function AvisoPagosPendientes() {
  const { t } = useTranslation()
  const { slug } = useGym()
  const { gymId } = useMembresia()
  const [cuantos, setCuantos] = useState<number | null>(null)

  useEffect(() => {
    let vigente = true
    supabase
      .from('pagos')
      .select('id', { count: 'exact', head: true })
      .eq('gym_id', gymId)
      .eq('estado', 'pendiente')
      .then(({ count }) => vigente && setCuantos(count ?? 0))
    return () => {
      vigente = false
    }
  }, [gymId])

  if (cuantos === null) return null
  if (cuantos === 0) {
    return (
      <section className="flex max-w-xl flex-wrap items-center justify-between gap-3 rounded-2xl border bg-card p-5">
        <span className="text-sm text-muted-foreground">{t('bandeja.sinPendientesPanel')}</span>
        <Link to={rutasAdmin.pagos(slug)} className={buttonVariants({ variant: 'outline', className: 'h-11 rounded-xl' })}>
          {t('bandeja.verPagos')}
        </Link>
      </section>
    )
  }

  return (
    <section className="flex max-w-xl flex-wrap items-center justify-between gap-3 rounded-2xl border border-alerta bg-card p-5">
      <span className="titulo text-xl">{t('bandeja.avisoPanel', { count: cuantos })}</span>
      <Link to={rutasAdmin.pagos(slug)} className={buttonVariants({ className: 'h-11 rounded-xl font-bold' })}>
        {t('bandeja.revisar')}
      </Link>
    </section>
  )
}
