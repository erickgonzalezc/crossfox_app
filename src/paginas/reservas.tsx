import { Check, Clock, Users } from 'lucide-react'
import { useEffect, useState } from 'react'
import { useTranslation } from 'react-i18next'

import { Aviso } from '@/components/formulario'
import { Button } from '@/components/ui/button'
import {
  diaDeLaSemana,
  fechaHoy,
  formatearDiaSemana,
  formatearHora,
  formatearHoraDelDia,
  horaActual,
  partesDia,
  sumarDias,
} from '@/i18n/formato'
import type es from '@/i18n/textos/es.json'
import { supabase } from '@/lib/supabase'
import { cn } from '@/lib/utils'
import { useMembresia } from '@/sesion/contexto-membresia'

type Sesion = {
  id: string
  fecha_local: string
  inicia_en: string
  termina_en: string
  tipo_clase_id: string
  cupo: number
  estado: string
  motivo_cancelacion: string | null
}
type Tipo = { id: string; nombre: string; color: string }
type MiReserva = { id: string; sesion_id: string; estado: string }
type Semana = { sesiones: Sesion[]; ocupados: Map<string, number>; mias: MiReserva[] }
type Reglas = { corte: number; apertura: number }

/** Los códigos que reservar_clase() y cancelar_reserva() mandan en el hint. */
type CodigoError = keyof typeof es.reservas.errores
const CODIGOS = new Set<string>([
  'cuenta_no_activa',
  'perfil_incompleto',
  'sesion_cancelada',
  'cerrada',
  'fuera_de_ventana',
  'sin_plan',
  'congelada',
  'tipo_no_permitido',
  'limite_semanal',
  'sin_clases',
  'penalizado',
  'ya_reservo_dia',
  'ya_reservada',
  'llena',
  'no_cancelable',
] satisfies CodigoError[])

const CORTE_POR_DEFECTO = 15
const APERTURA_POR_DEFECTO = 0

/**
 * /{gym}/reservas (F3-07): la semana del atleta, de lunes a domingo. Ve las
 * clases de cada día, los lugares que quedan, y reserva o cancela. Las reglas
 * las aplica la base (reservar_clase, cancelar_reserva); aquí solo se muestra
 * lo que va a pasar y, si la base dice que no, por qué.
 */
export function Reservas() {
  const { t } = useTranslation()
  const { gymId, id: miembroId } = useMembresia()
  const [hoy] = useState(fechaHoy)
  const lunes = sumarDias(hoy, 1 - diaDeLaSemana(hoy))
  const [semana, setSemana] = useState<0 | 1>(0)
  const [dia, setDia] = useState(hoy)
  const [tipos, setTipos] = useState<Tipo[] | null>(null)
  const [reglas, setReglas] = useState<Reglas | null>(null)
  const [datos, setDatos] = useState<Semana | null>(null)
  const [error, setError] = useState(false)
  const [recargas, setRecargas] = useState(0)
  // La hora avanza sola: al llegar el corte, la clase se muestra cerrada.
  const [ahora, setAhora] = useState(Date.now)

  useEffect(() => {
    const reloj = setInterval(() => setAhora(Date.now()), 30_000)
    return () => clearInterval(reloj)
  }, [])

  const desde = sumarDias(lunes, semana * 7)
  const hasta = sumarDias(desde, 6)

  // F3-08: cupos en vivo. La base avisa por el canal privado del gym cuando
  // cambian los lugares de una sesión (solo el id, nunca quién reservó); aquí
  // se vuelve a pedir la semana. Se recarga también al reconectarse y al volver
  // a la pestaña, por si un aviso se perdió mientras el celular dormía.
  useEffect(() => {
    let vivo = true
    let espera: ReturnType<typeof setTimeout> | undefined
    let conectado = false
    const recargar = () => {
      clearTimeout(espera)
      espera = setTimeout(() => setRecargas((n) => n + 1), 400)
    }
    const canal = supabase
      .channel(`cupos:${gymId}`, { config: { private: true } })
      .on('broadcast', { event: 'cupos' }, recargar)
    supabase.realtime.setAuth().then(() => {
      if (!vivo) return
      canal.subscribe((estado) => {
        if (estado !== 'SUBSCRIBED') return
        // La primera vez ya se cargó; después, es una reconexión.
        if (conectado) recargar()
        conectado = true
      })
    })
    const alVolver = () => {
      if (document.visibilityState === 'visible') recargar()
    }
    document.addEventListener('visibilitychange', alVolver)
    return () => {
      vivo = false
      clearTimeout(espera)
      document.removeEventListener('visibilitychange', alVolver)
      supabase.removeChannel(canal)
    }
  }, [gymId])

  useEffect(() => {
    let vigente = true
    Promise.all([
      supabase.from('tipos_clase').select('id, nombre, color').eq('gym_id', gymId),
      supabase.from('gyms').select('configuracion').eq('id', gymId).single(),
    ]).then(([tiposRes, gymRes]) => {
      if (!vigente) return
      if (tiposRes.error || gymRes.error) return setError(true)
      const config = gymRes.data.configuracion as Record<string, unknown>
      setTipos(tiposRes.data)
      setReglas({
        corte: Number(config.corte_reserva_min ?? CORTE_POR_DEFECTO),
        apertura: Number(config.apertura_semana_hora ?? APERTURA_POR_DEFECTO),
      })
    })
    return () => {
      vigente = false
    }
  }, [gymId])

  useEffect(() => {
    let vigente = true
    Promise.all([
      supabase
        .from('sesiones')
        .select('id, fecha_local, inicia_en, termina_en, tipo_clase_id, cupo, estado, motivo_cancelacion')
        .eq('gym_id', gymId)
        .gte('fecha_local', desde)
        .lte('fecha_local', hasta)
        .order('inicia_en'),
      supabase.rpc('cupos_sesiones', { p_gym_id: gymId, p_desde: desde, p_hasta: hasta }),
      supabase
        .from('reservas')
        .select('id, sesion_id, estado')
        .eq('miembro_id', miembroId)
        .in('estado', ['reservada', 'en_espera'])
        .gte('fecha_local', desde)
        .lte('fecha_local', hasta),
    ]).then(([sesiones, cupos, mias]) => {
      if (!vigente) return
      if (sesiones.error || cupos.error || mias.error) return setError(true)
      setDatos({
        sesiones: sesiones.data,
        ocupados: new Map(cupos.data.map((c) => [c.sesion_id, c.ocupados])),
        mias: mias.data,
      })
    })
    return () => {
      vigente = false
    }
  }, [gymId, miembroId, desde, hasta, recargas])

  if (error) return <Aviso tipo="error">{t('reservas.errorCarga')}</Aviso>
  if (!tipos || !reglas || !datos) return <div className="h-96" aria-busy="true" />

  // La semana siguiente abre el sábado a la hora de apertura (o ya es domingo).
  // La base lo vuelve a revisar con su propia hora.
  const isoHoy = diaDeLaSemana(hoy)
  const siguienteAbierta = isoHoy === 7 || (isoHoy === 6 && horaActual() >= reglas.apertura)
  const cerradaLaSemana = semana === 1 && !siguienteAbierta
  const dias = Array.from({ length: 7 }, (_, i) => sumarDias(desde, i))
  const delDia = datos.sesiones.filter((s) => s.fecha_local === dia)
  const sesionDeMiDia = datos.mias.find(
    (r) => r.estado === 'reservada' && datos.sesiones.find((s) => s.id === r.sesion_id)?.fecha_local === dia,
  )

  const cambiarSemana = (n: 0 | 1) => {
    setSemana(n)
    setDia(n === 0 ? hoy : sumarDias(lunes, 7))
  }

  return (
    <section className="mx-auto flex w-full max-w-md flex-col gap-4">
      <h1 className="titulo text-[34px]">{t('reservas.titulo')}</h1>

      <div className="grid grid-cols-2 gap-2" role="group" aria-label={t('reservas.semana')}>
        {([0, 1] as const).map((n) => (
          <button
            key={n}
            type="button"
            aria-pressed={semana === n}
            onClick={() => cambiarSemana(n)}
            className={cn(
              'h-10 rounded-full border text-sm font-semibold',
              semana === n ? 'border-primary bg-primary text-primary-foreground' : 'text-muted-foreground',
            )}
          >
            {t(n === 0 ? 'reservas.estaSemana' : 'reservas.proximaSemana')}
          </button>
        ))}
      </div>

      <div className="grid grid-cols-7 gap-1" role="group" aria-label={t('reservas.dia')}>
        {dias.map((fecha) => {
          const { dia: nombre, numero } = partesDia(fecha)
          const pasado = fecha < hoy
          const tengo = datos.mias.some(
            (r) => r.estado === 'reservada' && datos.sesiones.find((s) => s.id === r.sesion_id)?.fecha_local === fecha,
          )
          return (
            <button
              key={fecha}
              type="button"
              disabled={pasado}
              aria-pressed={dia === fecha}
              aria-label={formatearDiaSemana(fecha)}
              onClick={() => setDia(fecha)}
              className={cn(
                'flex flex-col items-center gap-0.5 rounded-xl border py-2 text-xs disabled:opacity-40',
                dia === fecha ? 'border-primary bg-primary text-primary-foreground' : 'bg-card',
              )}
            >
              <span className="capitalize">{nombre}</span>
              <span className="text-base font-bold">{numero}</span>
              <span
                aria-hidden
                className={cn('size-1.5 rounded-full', tengo ? (dia === fecha ? 'bg-background' : 'bg-exito') : '')}
              />
            </button>
          )
        })}
      </div>

      {cerradaLaSemana && (
        <p className="flex gap-2 rounded-2xl border border-alerta p-4 text-sm">
          <Clock className="mt-0.5 size-4 shrink-0 text-alerta" aria-hidden />
          {t('reservas.abreSabado', { hora: formatearHoraDelDia(`${reglas.apertura}:00`) })}
        </p>
      )}

      <h2 className="titulo text-2xl capitalize">{formatearDiaSemana(dia)}</h2>

      {delDia.length === 0 && <p className="text-sm text-muted-foreground">{t('reservas.sinClases')}</p>}
      <ul className="flex flex-col gap-3">
        {delDia.map((s) => (
          <TarjetaClase
            key={s.id}
            sesion={s}
            tipo={tipos.find((tc) => tc.id === s.tipo_clase_id)}
            ocupados={datos.ocupados.get(s.id) ?? 0}
            mia={datos.mias.find((r) => r.sesion_id === s.id)}
            otraEseDia={sesionDeMiDia != null && sesionDeMiDia.sesion_id !== s.id}
            semanaCerrada={cerradaLaSemana}
            corte={reglas.corte}
            ahora={ahora}
            alCambiar={() => setRecargas((n) => n + 1)}
          />
        ))}
      </ul>
    </section>
  )
}

function TarjetaClase({
  sesion,
  tipo,
  ocupados,
  mia,
  otraEseDia,
  semanaCerrada,
  corte,
  ahora,
  alCambiar,
}: {
  sesion: Sesion
  tipo: Tipo | undefined
  ocupados: number
  mia: MiReserva | undefined
  otraEseDia: boolean
  semanaCerrada: boolean
  corte: number
  ahora: number
  alCambiar: () => void
}) {
  const { t } = useTranslation()
  const [ocupado, setOcupado] = useState(false)
  const [confirmando, setConfirmando] = useState(false)
  const [mensaje, setMensaje] = useState<{ tipo: 'error' | 'ok'; texto: string } | null>(null)

  const cancelada = sesion.estado === 'cancelada'
  const cierre = Date.parse(sesion.inicia_en) - corte * 60_000
  const cerrada = ahora > cierre
  const quedan = Math.max(sesion.cupo - ocupados, 0)
  const reservada = mia?.estado === 'reservada'

  const explicar = (hint: string | undefined) =>
    t(hint && CODIGOS.has(hint) ? `reservas.errores.${hint as CodigoError}` : 'reservas.errores.generico', {
      minutos: corte,
    })

  const reservar = () => {
    setOcupado(true)
    setMensaje(null)
    supabase.rpc('reservar_clase', { p_sesion_id: sesion.id }).then(({ error }) => {
      setOcupado(false)
      if (error) setMensaje({ tipo: 'error', texto: explicar(error.hint) })
      else {
        setMensaje({ tipo: 'ok', texto: t('reservas.reservada') })
        alCambiar()
      }
    })
  }

  const cancelar = () => {
    if (!mia) return
    setOcupado(true)
    setMensaje(null)
    supabase.rpc('cancelar_reserva', { p_reserva_id: mia.id }).then(({ error }) => {
      setOcupado(false)
      setConfirmando(false)
      if (error) setMensaje({ tipo: 'error', texto: explicar(error.hint) })
      else {
        setMensaje({ tipo: 'ok', texto: t('reservas.cancelada') })
        alCambiar()
      }
    })
  }

  return (
    <li
      className={cn(
        'flex flex-col gap-3 rounded-2xl border bg-card p-4',
        reservada && 'border-exito',
        (cancelada || (cerrada && !reservada)) && 'opacity-70',
      )}
    >
      <div className="flex items-start gap-3">
        <span aria-hidden className="mt-1.5 size-3 shrink-0 rounded-full" style={{ backgroundColor: tipo?.color }} />
        <div className="flex flex-1 flex-col gap-0.5">
          <span className={cn('text-lg font-bold', cancelada && 'line-through')}>
            {formatearHora(new Date(sesion.inicia_en))} – {formatearHora(new Date(sesion.termina_en))}
          </span>
          <span className="text-sm">{tipo?.nombre ?? '—'}</span>
          {!cancelada && (
            <span className="flex items-center gap-1 text-sm text-muted-foreground">
              <Users className="size-3.5" aria-hidden />
              {quedan === 0 ? t('reservas.llena') : t('reservas.quedan', { count: quedan, cupo: sesion.cupo })}
            </span>
          )}
        </div>
        {reservada && (
          <span className="flex items-center gap-1 rounded-full bg-exito px-2.5 py-1 text-xs font-bold text-background">
            <Check className="size-3.5" aria-hidden />
            {t('reservas.tuReserva')}
          </span>
        )}
      </div>

      {cancelada && (
        <p className="text-sm text-destructive">{t('reservas.claseCancelada', { motivo: sesion.motivo_cancelacion })}</p>
      )}

      {!cancelada && reservada && !cerrada && !confirmando && (
        <Button variant="outline" className="h-11 rounded-xl" disabled={ocupado} onClick={() => setConfirmando(true)}>
          {t('reservas.cancelar')}
        </Button>
      )}
      {!cancelada && reservada && !cerrada && confirmando && (
        <div className="flex flex-col gap-2 rounded-xl border p-3">
          <p className="text-sm">{t('reservas.confirmarCancelar', { minutos: corte })}</p>
          <div className="grid grid-cols-2 gap-2">
            <Button variant="outline" className="h-11 rounded-xl" disabled={ocupado} onClick={() => setConfirmando(false)}>
              {t('reservas.noCancelar')}
            </Button>
            <Button
              variant="destructive"
              className="h-11 rounded-xl"
              disabled={ocupado}
              aria-busy={ocupado}
              onClick={cancelar}
            >
              {t('reservas.siCancelar')}
            </Button>
          </div>
        </div>
      )}
      {!cancelada && reservada && cerrada && (
        <p className="text-sm text-muted-foreground">{t('reservas.yaNoSeCancela', { minutos: corte })}</p>
      )}

      {!cancelada && !reservada && (
        <>
          {cerrada ? (
            <p className="text-sm text-muted-foreground">{t('reservas.cerrada')}</p>
          ) : otraEseDia ? (
            <p className="text-sm text-muted-foreground">{t('reservas.otraEseDia')}</p>
          ) : (
            <Button
              className="h-11 rounded-xl font-bold"
              disabled={ocupado || quedan === 0 || semanaCerrada}
              aria-busy={ocupado}
              onClick={reservar}
            >
              {t(quedan === 0 ? 'reservas.llena' : 'reservas.reservar')}
            </Button>
          )}
        </>
      )}

      {mensaje && <Aviso tipo={mensaje.tipo}>{mensaje.texto}</Aviso>}
    </li>
  )
}
