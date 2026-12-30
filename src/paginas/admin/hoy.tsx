import { Check, ChevronDown, ChevronLeft, ChevronRight, Users } from 'lucide-react'
import { useEffect, useState } from 'react'
import { useTranslation } from 'react-i18next'

import { Aviso } from '@/components/formulario'
import { Button } from '@/components/ui/button'
import { fechaHoy, formatearDiaSemana, formatearHora, sumarDias } from '@/i18n/formato'
import { supabase } from '@/lib/supabase'
import { cn } from '@/lib/utils'
import { useAvisosCupos } from '@/reservas/en-vivo'
import { explicarError } from '@/reservas/errores'
import { useMembresia } from '@/sesion/contexto-membresia'

import { AnunciosDelGym } from '@/paginas/anuncios'
import { InscritosSesion } from './inscritos-sesion'

type Sesion = {
  id: string
  inicia_en: string
  termina_en: string
  tipo_clase_id: string
  coach_id: string | null
  cupo: number
  estado: string
  motivo_cancelacion: string | null
}
type Datos = {
  sesiones: Sesion[]
  tipos: Map<string, { nombre: string; color: string }>
  coaches: Map<string, string>
  ocupados: Map<string, number>
  /** Mi reserva (no cancelada) por sesión. */
  mias: Map<string, { id: string; estado: string }>
}

const CORTE_POR_DEFECTO = 15
/** Hasta dónde se puede mover el día: una semana atrás, dos adelante (lo que genera el horario). */
const DIAS_ATRAS = 7
const DIAS_ADELANTE = 14

/**
 * /{gym}/admin: lo primero que ve el staff (coach o admin). Las clases del día,
 * quién va a cada una, reservar para mí (el staff entrena sin plan) y reservar
 * o cancelar a nombre de un atleta. Cualquier coach ve todas las clases.
 */
export function Hoy() {
  const { t } = useTranslation()
  const { gymId, id: miembroId } = useMembresia()
  const [hoy] = useState(fechaHoy)
  const [dia, setDia] = useState(hoy)
  const [datos, setDatos] = useState<Datos | null>(null)
  const [corte, setCorte] = useState(CORTE_POR_DEFECTO)
  const [error, setError] = useState(false)
  const [propias, setPropias] = useState(0)
  const [abierta, setAbierta] = useState<string | null>(null)
  const [ahora, setAhora] = useState(Date.now)
  const avisos = useAvisosCupos(gymId)

  useEffect(() => {
    const reloj = setInterval(() => setAhora(Date.now()), 30_000)
    return () => clearInterval(reloj)
  }, [])

  useEffect(() => {
    let vigente = true
    Promise.all([
      supabase
        .from('sesiones')
        .select('id, inicia_en, termina_en, tipo_clase_id, coach_id, cupo, estado, motivo_cancelacion')
        .eq('gym_id', gymId)
        .eq('fecha_local', dia)
        .order('inicia_en'),
      supabase.from('tipos_clase').select('id, nombre, color').eq('gym_id', gymId),
      supabase.from('miembros').select('id, nombre').eq('gym_id', gymId).overlaps('roles', ['coach', 'admin']),
      supabase.rpc('cupos_sesiones', { p_gym_id: gymId, p_desde: dia, p_hasta: dia }),
      supabase
        .from('reservas')
        .select('id, sesion_id, estado')
        .eq('miembro_id', miembroId)
        .eq('fecha_local', dia)
        .neq('estado', 'cancelada'),
      supabase.from('gyms').select('configuracion').eq('id', gymId).single(),
    ]).then(([s, tc, m, c, r, g]) => {
      if (!vigente) return
      if (s.error || tc.error || m.error || c.error || r.error) return setError(true)
      const config = (g.data?.configuracion ?? {}) as Record<string, unknown>
      setCorte(Number(config.corte_reserva_min ?? CORTE_POR_DEFECTO))
      setDatos({
        sesiones: s.data,
        tipos: new Map(tc.data.map((x) => [x.id, x])),
        coaches: new Map(m.data.map((x) => [x.id, x.nombre])),
        ocupados: new Map(c.data.map((x) => [x.sesion_id, x.ocupados])),
        mias: new Map(r.data.map((x) => [x.sesion_id, x])),
      })
    })
    return () => {
      vigente = false
    }
  }, [gymId, miembroId, dia, propias, avisos])

  if (error) return <Aviso tipo="error">{t('hoy.errorCarga')}</Aviso>

  // La clase que se abre sola: la próxima que no ha terminado.
  const siguiente = datos?.sesiones.find((s) => s.estado === 'programada' && Date.parse(s.termina_en) > ahora)
  const abiertaAhora = abierta ?? siguiente?.id ?? null
  const cambiarDia = (n: number) => {
    setDia(sumarDias(dia, n))
    setAbierta(null)
  }

  return (
    <section className="mx-auto flex w-full max-w-2xl flex-col gap-4">
      <div className="flex items-center justify-between gap-2">
        <Button
          variant="outline"
          className="size-10 rounded-full p-0"
          aria-label={t('hoy.anterior')}
          disabled={dia <= sumarDias(hoy, -DIAS_ATRAS)}
          onClick={() => cambiarDia(-1)}
        >
          <ChevronLeft aria-hidden />
        </Button>
        <div className="flex flex-col items-center">
          <h1 className="titulo text-[30px]">{dia === hoy ? t('hoy.titulo') : t('hoy.otroDia')}</h1>
          <span className="text-sm text-muted-foreground first-letter:uppercase">{formatearDiaSemana(dia)}</span>
        </div>
        <Button
          variant="outline"
          className="size-10 rounded-full p-0"
          aria-label={t('hoy.siguiente')}
          disabled={dia >= sumarDias(hoy, DIAS_ADELANTE)}
          onClick={() => cambiarDia(1)}
        >
          <ChevronRight aria-hidden />
        </Button>
      </div>

      {dia === hoy && <AnunciosDelGym />}
      {dia !== hoy && (
        <button type="button" className="self-center text-sm text-primary underline" onClick={() => {
            setDia(hoy)
            setAbierta(null)
          }}>
          {t('hoy.volverHoy')}
        </button>
      )}

      {!datos ? (
        <div className="h-64" aria-busy="true" />
      ) : datos.sesiones.length === 0 ? (
        <p className="text-sm text-muted-foreground">{t('hoy.sinClases')}</p>
      ) : (
        <ul className="flex flex-col gap-3">
          {datos.sesiones.map((s) => (
            <TarjetaSesion
              key={s.id}
              sesion={s}
              tipo={datos.tipos.get(s.tipo_clase_id)}
              coach={s.coach_id ? datos.coaches.get(s.coach_id) : undefined}
              ocupados={datos.ocupados.get(s.id) ?? 0}
              mia={datos.mias.get(s.id)}
              tengoOtra={[...datos.mias.keys()].some((id) => id !== s.id)}
              abierta={abiertaAhora === s.id}
              alAbrir={() => setAbierta(abiertaAhora === s.id ? '' : s.id)}
              corte={corte}
              ahora={ahora}
              avisos={avisos + propias}
              alCambiar={() => setPropias((n) => n + 1)}
            />
          ))}
        </ul>
      )}
    </section>
  )
}

function TarjetaSesion({
  sesion,
  tipo,
  coach,
  ocupados,
  mia,
  tengoOtra,
  abierta,
  alAbrir,
  corte,
  ahora,
  avisos,
  alCambiar,
}: {
  sesion: Sesion
  tipo: { nombre: string; color: string } | undefined
  coach: string | undefined
  ocupados: number
  mia: { id: string; estado: string } | undefined
  tengoOtra: boolean
  abierta: boolean
  alAbrir: () => void
  corte: number
  ahora: number
  avisos: number
  alCambiar: () => void
}) {
  const { t } = useTranslation()
  const [ocupado, setOcupado] = useState(false)
  const [mensaje, setMensaje] = useState<string | null>(null)

  const cancelada = sesion.estado === 'cancelada'
  const cerrada = ahora > Date.parse(sesion.inicia_en) - corte * 60_000
  const termino = ahora >= Date.parse(sesion.termina_en)
  const llena = ocupados >= sesion.cupo

  const accion = (llamada: PromiseLike<{ error: { hint?: string } | null }>) => {
    setOcupado(true)
    setMensaje(null)
    llamada.then(({ error }) => {
      setOcupado(false)
      if (error) setMensaje(explicarError(t, error.hint, corte))
      else alCambiar()
    })
  }

  return (
    <li className={cn('flex flex-col gap-3 rounded-2xl border bg-card p-4', mia && 'border-exito', termino && 'opacity-70')}>
      <button type="button" onClick={alAbrir} aria-expanded={abierta} className="flex items-start gap-3 text-left">
        <span aria-hidden className="mt-1.5 size-3 shrink-0 rounded-full" style={{ backgroundColor: tipo?.color }} />
        <span className="flex flex-1 flex-col gap-0.5">
          <span className={cn('text-lg font-bold', cancelada && 'line-through')}>
            {formatearHora(new Date(sesion.inicia_en))} – {formatearHora(new Date(sesion.termina_en))}
          </span>
          <span className="text-sm">
            {tipo?.nombre ?? '—'} · {coach ?? t('clases.sinCoach')}
          </span>
          {!cancelada && (
            <span className={cn('flex items-center gap-1 text-sm text-muted-foreground', llena && 'font-semibold text-foreground')}>
              <Users className="size-3.5" aria-hidden />
              {t('clases.ocupados', { n: ocupados, cupo: sesion.cupo })}
            </span>
          )}
        </span>
        {mia && (
          <span className="flex items-center gap-1 rounded-full bg-exito px-2.5 py-1 text-xs font-bold text-background">
            <Check className="size-3.5" aria-hidden />
            {t('hoy.voy')}
          </span>
        )}
        <ChevronDown className={cn('mt-1 size-5 text-muted-foreground transition-transform', abierta && 'rotate-180')} aria-hidden />
      </button>

      {cancelada && <p className="text-sm text-destructive">{t('clases.canceladaPor', { motivo: sesion.motivo_cancelacion })}</p>}

      {!cancelada && !cerrada && !mia && !tengoOtra && (
        <Button
          variant="outline"
          className="h-10 rounded-xl"
          disabled={ocupado || llena}
          aria-busy={ocupado}
          onClick={() => accion(supabase.rpc('reservar_clase', { p_sesion_id: sesion.id }))}
        >
          {t(llena ? 'reservas.llena' : 'hoy.reservarParaMi')}
        </Button>
      )}
      {!cancelada && !cerrada && mia && (
        <Button
          variant="ghost"
          className="h-10 rounded-xl"
          disabled={ocupado}
          aria-busy={ocupado}
          onClick={() => accion(supabase.rpc('cancelar_reserva', { p_reserva_id: mia.id }))}
        >
          {t('hoy.noVoy')}
        </Button>
      )}
      {mensaje && <Aviso tipo="error">{mensaje}</Aviso>}

      {abierta && !cancelada && (
        <div className="border-t pt-3">
          <InscritosSesion sesion={sesion} avisos={avisos} alCambiar={alCambiar} compacto />
        </div>
      )}
    </li>
  )
}
