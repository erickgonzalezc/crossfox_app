import { Check, Clock, Hourglass, Users } from 'lucide-react'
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
import { supabase } from '@/lib/supabase'
import { cn } from '@/lib/utils'
import { urlsFotos } from '@/perfil/foto'
import { AvisoFalta } from '@/reservas/aviso-falta'
import { AvisoPromocion } from '@/reservas/aviso-promocion'
import { useAvisosCupos } from '@/reservas/en-vivo'
import { explicarError } from '@/reservas/errores'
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
type MiReserva = { id: string; sesion_id: string; estado: string; origen: string }
/** Quien ocupa un lugar en una clase: nombre, inicial del apellido y foto (inscritos_sesiones). */
type Inscrito = { nombre: string; inicial: string | null; foto: string | null; soyYo: boolean }
/** F5-06: cuántos esperan en una clase y mi lugar en la fila (null si no estoy). */
type Espera = { enEspera: number; miLugar: number | null }
type Semana = {
  sesiones: Sesion[]
  ocupados: Map<string, number>
  espera: Map<string, Espera>
  mias: MiReserva[]
  inscritos: Map<string, Inscrito[]>
}
type Reglas = { corte: number; apertura: number }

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

  // F3-08: se vuelve a pedir la semana cuando la base avisa que cambiaron los lugares.
  const avisos = useAvisosCupos(gymId)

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
        .select('id, sesion_id, estado, origen')
        .eq('miembro_id', miembroId)
        .in('estado', ['reservada', 'en_espera'])
        .gte('fecha_local', desde)
        .lte('fecha_local', hasta),
      supabase.rpc('inscritos_sesiones', { p_gym_id: gymId, p_desde: desde, p_hasta: hasta }),
      supabase.rpc('lista_espera_sesiones', { p_gym_id: gymId, p_desde: desde, p_hasta: hasta }),
    ]).then(async ([sesiones, cupos, mias, inscritos, espera]) => {
      if (!vigente) return
      if (sesiones.error || cupos.error || mias.error || inscritos.error || espera.error) return setError(true)
      // Las fotos se ven con URLs firmadas, todas en una sola llamada.
      const fotos = await urlsFotos([...new Set(inscritos.data.flatMap((i) => (i.foto_path ? [i.foto_path] : [])))])
      if (!vigente) return
      const porSesion = new Map<string, Inscrito[]>()
      for (const i of inscritos.data) {
        const lista = porSesion.get(i.sesion_id) ?? []
        lista.push({
          nombre: i.nombre,
          inicial: i.inicial,
          foto: i.foto_path ? (fotos.get(i.foto_path) ?? null) : null,
          soyYo: i.soy_yo,
        })
        porSesion.set(i.sesion_id, lista)
      }
      setDatos({
        sesiones: sesiones.data,
        ocupados: new Map(cupos.data.map((c) => [c.sesion_id, c.ocupados])),
        espera: new Map(espera.data.map((e) => [e.sesion_id, { enEspera: e.en_espera, miLugar: e.mi_lugar }])),
        mias: mias.data,
        inscritos: porSesion,
      })
    })
    return () => {
      vigente = false
    }
  }, [gymId, miembroId, desde, hasta, recargas, avisos])

  if (error) return <Aviso tipo="error">{t('reservas.errorCarga')}</Aviso>
  if (!tipos || !reglas || !datos) return <div className="h-96" aria-busy="true" />

  // La semana siguiente abre el sábado a la hora de apertura (o ya es domingo).
  // La base lo vuelve a revisar con su propia hora.
  const isoHoy = diaDeLaSemana(hoy)
  const siguienteAbierta = isoHoy === 7 || (isoHoy === 6 && horaActual() >= reglas.apertura)
  const cerradaLaSemana = semana === 1 && !siguienteAbierta
  const dias = Array.from({ length: 7 }, (_, i) => sumarDias(desde, i))
  const todasDelDia = datos.sesiones.filter((s) => s.fecha_local === dia)
  // F3-14: se esconden las clases que ya cerraron la reserva, salvo donde
  // el atleta tiene lugar o está en espera (ahí ve el estado de lo suyo).
  const delDia = todasDelDia.filter(
    (s) =>
      Date.parse(s.inicia_en) - reglas.corte * 60_000 >= ahora ||
      datos.mias.some((r) => r.sesion_id === s.id && (r.estado === 'reservada' || r.estado === 'en_espera')),
  )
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

      <AvisoFalta miembroId={miembroId} hoy={hoy} recargas={recargas} />
      <AvisoPromocion
        promovidas={datos.mias.flatMap((r) => {
          const sesion = datos.sesiones.find((s) => s.id === r.sesion_id)
          return r.estado === 'reservada' && r.origen === 'lista_espera' && sesion && Date.parse(sesion.inicia_en) > ahora
            ? [{ id: r.id, sesion }]
            : []
        })}
      />

      {cerradaLaSemana && (
        <p className="flex gap-2 rounded-2xl border border-alerta p-4 text-sm">
          <Clock className="mt-0.5 size-4 shrink-0 text-alerta" aria-hidden />
          {t('reservas.abreSabado', { hora: formatearHoraDelDia(`${reglas.apertura}:00`) })}
        </p>
      )}

      <h2 className="titulo text-2xl first-letter:uppercase">{formatearDiaSemana(dia)}</h2>

      {delDia.length === 0 && (
        <p className="text-sm text-muted-foreground">
          {t(todasDelDia.length === 0 ? 'reservas.sinClases' : 'reservas.yaNoQuedan')}
        </p>
      )}
      <ul className="flex flex-col gap-3">
        {delDia.map((s) => (
          <TarjetaClase
            key={s.id}
            sesion={s}
            tipo={tipos.find((tc) => tc.id === s.tipo_clase_id)}
            ocupados={datos.ocupados.get(s.id) ?? 0}
            espera={datos.espera.get(s.id)}
            mia={datos.mias.find((r) => r.sesion_id === s.id)}
            inscritos={datos.inscritos.get(s.id) ?? []}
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
  espera,
  mia,
  inscritos,
  otraEseDia,
  semanaCerrada,
  corte,
  ahora,
  alCambiar,
}: {
  sesion: Sesion
  tipo: Tipo | undefined
  ocupados: number
  espera: Espera | undefined
  mia: MiReserva | undefined
  inscritos: Inscrito[]
  otraEseDia: boolean
  semanaCerrada: boolean
  corte: number
  ahora: number
  alCambiar: () => void
}) {
  const { t } = useTranslation()
  const [ocupado, setOcupado] = useState(false)
  const [confirmando, setConfirmando] = useState(false)
  const [verQuienVa, setVerQuienVa] = useState(false)
  const [mensaje, setMensaje] = useState<{ tipo: 'error' | 'ok'; texto: string } | null>(null)

  const cancelada = sesion.estado === 'cancelada'
  const cierre = Date.parse(sesion.inicia_en) - corte * 60_000
  const cerrada = ahora > cierre
  const quedan = Math.max(sesion.cupo - ocupados, 0)
  const reservada = mia?.estado === 'reservada'
  const esperando = mia?.estado === 'en_espera'

  const explicar = (hint: string | undefined) => explicarError(t, hint, corte)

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

  /** F5-06: con la clase llena, a la lista de espera. */
  const esperar = () => {
    setOcupado(true)
    setMensaje(null)
    supabase.rpc('unirse_lista_espera', { p_sesion_id: sesion.id }).then(({ error }) => {
      setOcupado(false)
      if (error) setMensaje({ tipo: 'error', texto: explicar(error.hint) })
      else {
        setMensaje({ tipo: 'ok', texto: t('reservas.enListaOk') })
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
        setMensaje({ tipo: 'ok', texto: t(esperando ? 'reservas.salisteDeLista' : 'reservas.cancelada') })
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
        {esperando && !cerrada && (
          <span className="flex items-center gap-1 rounded-full border border-alerta px-2.5 py-1 text-xs font-bold text-alerta">
            <Hourglass className="size-3.5" aria-hidden />
            {espera?.miLugar ? t('reservas.tuLugar', { lugar: espera.miLugar }) : t('reservas.enLista')}
          </span>
        )}
        {esperando && cerrada && (
          <span className="rounded-full border px-2.5 py-1 text-xs font-bold text-muted-foreground">
            {t('reservas.listaCerrada')}
          </span>
        )}
      </div>

      {reservada && mia?.origen === 'lista_espera' && (
        <p className="text-sm text-exito">{t('reservas.desdeLista')}</p>
      )}

      {cancelada && (
        <p className="text-sm text-destructive">{t('reservas.claseCancelada', { motivo: sesion.motivo_cancelacion })}</p>
      )}

      {!cancelada && inscritos.length > 0 && (
        <QuienVa inscritos={inscritos} abierto={verQuienVa} alTocar={() => setVerQuienVa((v) => !v)} />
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

      {/* F5-08: la lista cierra con las reservas; después nadie pasa a reservado. */}
      {!cancelada && esperando && cerrada && (
        <p className="text-sm text-muted-foreground">{t('reservas.listaCerradaAyuda', { minutos: corte })}</p>
      )}
      {!cancelada && esperando && !cerrada && (
        <>
          <p className="text-sm text-muted-foreground">
            {t('reservas.esperaAyuda')} {t('reservas.listaCierra', { hora: formatearHora(new Date(cierre)) })}
          </p>
          {quedan > 0 && !cerrada && (
            <Button className="h-11 rounded-xl font-bold" disabled={ocupado} aria-busy={ocupado} onClick={reservar}>
              {t('reservas.reservar')}
            </Button>
          )}
          <Button variant="outline" className="h-11 rounded-xl" disabled={ocupado} aria-busy={ocupado} onClick={cancelar}>
            {t('reservas.salirDeLista')}
          </Button>
        </>
      )}

      {!cancelada && !reservada && !esperando && (
        <>
          {cerrada ? (
            <p className="text-sm text-muted-foreground">{t('reservas.cerrada')}</p>
          ) : otraEseDia ? (
            <p className="text-sm text-muted-foreground">{t('reservas.otraEseDia')}</p>
          ) : quedan === 0 ? (
            <>
              <Button
                variant="outline"
                className="h-11 rounded-xl font-bold"
                disabled={ocupado || semanaCerrada}
                aria-busy={ocupado}
                onClick={esperar}
              >
                <Hourglass aria-hidden />
                {t('reservas.unirmeALista')}
              </Button>
              <p className="text-xs text-muted-foreground">
                {espera && espera.enEspera > 0 && `${t('reservas.yaEsperan', { count: espera.enEspera })} `}
                {t('reservas.listaCierra', { hora: formatearHora(new Date(cierre)) })}
              </p>
            </>
          ) : (
            <Button
              className="h-11 rounded-xl font-bold"
              disabled={ocupado || semanaCerrada}
              aria-busy={ocupado}
              onClick={reservar}
            >
              {t('reservas.reservar')}
            </Button>
          )}
        </>
      )}

      {mensaje && <Aviso tipo={mensaje.tipo}>{mensaje.texto}</Aviso>}
    </li>
  )
}

/** Cuántas fotos se ven encimadas antes de "+N". */
const FOTOS_VISIBLES = 5

/**
 * Con quién entreno: las fotos de los inscritos, encimadas. Al tocarlas se abre
 * la lista con el nombre y la inicial del apellido.
 */
function QuienVa({ inscritos, abierto, alTocar }: { inscritos: Inscrito[]; abierto: boolean; alTocar: () => void }) {
  const { t } = useTranslation()
  const extra = inscritos.length - FOTOS_VISIBLES

  return (
    <div className="flex flex-col gap-2">
      <button
        type="button"
        onClick={alTocar}
        aria-expanded={abierto}
        className="flex items-center gap-3 self-start rounded-full py-0.5 pr-2 text-left hover:bg-background/60"
      >
        <span className="flex -space-x-2">
          {inscritos.slice(0, FOTOS_VISIBLES).map((i, n) => (
            <Avatar key={n} inscrito={i} className="size-8 ring-2 ring-card" />
          ))}
          {extra > 0 && (
            <span className="flex size-8 items-center justify-center rounded-full bg-elevada text-xs font-bold ring-2 ring-card">
              +{extra}
            </span>
          )}
        </span>
        <span className="text-sm text-muted-foreground">
          {t(abierto ? 'reservas.ocultarQuienVa' : 'reservas.verQuienVa', { count: inscritos.length })}
        </span>
      </button>
      {abierto && (
        <ul className="flex flex-col gap-2 rounded-xl border bg-background p-3">
          {inscritos.map((i, n) => (
            <li key={n} className="flex items-center gap-3 text-sm">
              <Avatar inscrito={i} className="size-9" />
              <span className="font-semibold">
                {[i.nombre, i.inicial && `${i.inicial}.`].filter(Boolean).join(' ')}
              </span>
              {i.soyYo && <span className="text-xs text-muted-foreground">{t('reservas.tu')}</span>}
            </li>
          ))}
        </ul>
      )}
    </div>
  )
}

/** La foto del inscrito o, si no tiene, sus iniciales. */
function Avatar({ inscrito, className }: { inscrito: Inscrito; className?: string }) {
  if (inscrito.foto) {
    return <img src={inscrito.foto} alt="" className={cn('shrink-0 rounded-full object-cover', className)} />
  }
  return (
    <span
      aria-hidden
      className={cn('flex shrink-0 items-center justify-center rounded-full bg-elevada text-xs font-bold', className)}
    >
      {inscrito.nombre.charAt(0).toUpperCase()}
      {inscrito.inicial ?? ''}
    </span>
  )
}
