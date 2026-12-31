import { Ban, CalendarX, ChevronDown, Pencil, Plus, Power, RotateCcw, Trash2, Trophy } from 'lucide-react'
import { useEffect, useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'
import { Link, useSearchParams } from 'react-router'

import { Aviso, Campo } from '@/components/formulario'
import { Button } from '@/components/ui/button'
import {
  diaDeLaSemana,
  fechaHoy,
  formatearDia,
  formatearDiaSemana,
  formatearFecha,
  formatearHora,
  formatearHoraDelDia,
  nombreDia,
  partesDia,
  sumarDias,
  sumarMinutos,
} from '@/i18n/formato'
import { supabase } from '@/lib/supabase'
import { cn } from '@/lib/utils'
import { useAvisosCupos } from '@/reservas/en-vivo'
import { useGym } from '@/rutas/contexto-gym'
import { rutasAdmin } from '@/rutas/rutas'
import { useMembresia } from '@/sesion/contexto-membresia'

import { InscritosSesion } from './inscritos-sesion'
import { ReglaNoShow } from './regla-no-show'
import { TiposClase, type TipoClase } from './tipos-clase'

const DIAS = [1, 2, 3, 4, 5, 6, 7] as const
/** Topes de la base (migración 20261229131653_plantillas_clase). */
const DURACION = { min: 15, max: 240 }
const CUPO = { min: 1, max: 100 }

type Plantilla = {
  id: string
  tipo_clase_id: string
  coach_id: string | null
  dia_semana: number
  hora_inicio: string
  duracion_min: number
  cupo: number
  vigente_desde: string
  vigente_hasta: string | null
  activa: boolean
}
type Persona = { id: string; nombre: string }

const COLUMNAS =
  'id, tipo_clase_id, coach_id, dia_semana, hora_inicio, duracion_min, cupo, vigente_desde, vigente_hasta, activa'

const hhmm = (hora: string) => hora.slice(0, 5)

type Pestana = 'calendario' | 'horario' | 'ajustes'
const PESTANAS: Pestana[] = ['calendario', 'horario', 'ajustes']

/**
 * /{gym}/admin/classes (F3-01): el horario de la semana. Cada clase es una
 * plantilla que se repite cada semana; las sesiones de cada fecha se generan
 * desde aquí (F3-02). El admin crea, edita y desactiva; el coach lo ve.
 *
 * F3-15: tres pestañas. Calendario (las clases de cada fecha, abre aquí),
 * Horario semanal (lo que se repite) y Ajustes (feriados, cierre automático
 * del pase de lista y tipos de clase).
 */
export function Clases() {
  const { t } = useTranslation()
  const { gymId, roles } = useMembresia()
  const admin = roles.includes('admin')
  const { slug } = useGym()
  const [hoy] = useState(fechaHoy)
  const [datos, setDatos] = useState<{ plantillas: Plantilla[]; tipos: TipoClase[]; staff: Persona[] } | null>(null)
  const [errorCarga, setErrorCarga] = useState(false)
  const [editando, setEditando] = useState<Plantilla | 'nueva' | null>(null)
  // F2-16: Planes enlaza aquí con ?tab=settings para crear tipos de clase.
  const [parametros] = useSearchParams()
  const [pestana, setPestana] = useState<Pestana>(() => (parametros.get('tab') === 'settings' ? 'ajustes' : 'calendario'))
  // El día que se ve en Horario semanal: abre en el de hoy.
  const [diaHorario, setDiaHorario] = useState(() => diaDeLaSemana(fechaHoy()))
  // El día que se quiere cerrar desde Próximas clases; n rehace el formulario con esa fecha.
  const [cerrarDia, setCerrarDia] = useState<{ fecha: string; n: number } | null>(null)
  const [recargas, setRecargas] = useState(0)
  const recargar = () => setRecargas((r) => r + 1)

  useEffect(() => {
    let vigente = true
    Promise.all([
      supabase.from('plantillas_clase').select(COLUMNAS).eq('gym_id', gymId).order('hora_inicio'),
      supabase.from('tipos_clase').select('id, nombre, color, activo').eq('gym_id', gymId).order('nombre'),
      supabase
        .from('miembros')
        .select('id, nombre, apellidos')
        .eq('gym_id', gymId)
        .eq('estado', 'activo')
        .overlaps('roles', ['coach', 'admin'])
        .order('nombre'),
    ]).then(([p, tc, m]) => {
      if (!vigente) return
      if (p.error || tc.error || m.error) {
        setErrorCarga(true)
        return
      }
      setDatos({
        plantillas: p.data,
        tipos: tc.data,
        staff: m.data.map((x) => ({ id: x.id, nombre: `${x.nombre} ${x.apellidos}`.trim() })),
      })
    })
    return () => {
      vigente = false
    }
  }, [gymId, recargas])

  const alGuardar = () => {
    setEditando(null)
    recargar()
  }

  // Lo que rige hoy o empieza después; lo terminado y lo desactivado, aparte.
  const vigentes = datos?.plantillas.filter((p) => p.activa && (!p.vigente_hasta || p.vigente_hasta >= hoy)) ?? []
  const otras = datos?.plantillas.filter((p) => !vigentes.includes(p)) ?? []
  const sinTipos = datos !== null && datos.tipos.every((tc) => !tc.activo)
  const delDia = vigentes.filter((p) => p.dia_semana === diaHorario)

  return (
    <div className="flex max-w-3xl flex-col gap-5">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <h1 className="titulo text-[34px]">{t('pantallas.clases')}</h1>
        {/* F7-12: los resultados de los atletas, por día y WOD. */}
        <Link
          to={rutasAdmin.resultados(slug)}
          className="flex h-10 items-center gap-2 rounded-full border px-4 text-sm font-semibold hover:bg-accent"
        >
          <Trophy aria-hidden className="size-4 text-primary" />
          {t('resultadosDia.boton')}
        </Link>
      </div>

      <div className="grid grid-cols-3 gap-2" role="tablist" aria-label={t('pantallas.clases')}>
        {PESTANAS.map((p) => (
          <button
            key={p}
            type="button"
            role="tab"
            aria-selected={pestana === p}
            onClick={() => setPestana(p)}
            className={cn(
              'h-10 rounded-full border px-2 text-sm font-semibold',
              pestana === p ? 'border-primary bg-primary text-primary-foreground' : 'text-muted-foreground',
            )}
          >
            {t(`clases.pestanas.${p}`)}
          </button>
        ))}
      </div>

      {errorCarga && <Aviso tipo="error">{t('clases.errorCarga')}</Aviso>}
      {!datos && !errorCarga && <div className="h-24" aria-busy="true" />}

      {datos && pestana === 'calendario' && (
        <>
          {vigentes.length === 0 && (
            <p className="rounded-2xl border bg-card p-5 text-sm text-muted-foreground">{t('clases.sinClases')}</p>
          )}
          <ProximasSesiones
            tipos={datos.tipos}
            staff={datos.staff}
            recargas={recargas}
            admin={admin}
            alCerrarDia={(fecha) => {
              setCerrarDia((antes) => ({ fecha, n: (antes?.n ?? 0) + 1 }))
              setPestana('ajustes')
            }}
          />
        </>
      )}

      {datos && pestana === 'horario' && (
        <div className="flex flex-col gap-4">
          <p className="text-sm text-muted-foreground">
            {t('clases.horarioAyuda')} {!admin && t('clases.soloAdminCambia')}
          </p>

          {admin && sinTipos && (
            <div className="flex flex-col gap-3">
              <Aviso tipo="ok">{t('clases.sinTipos')}</Aviso>
              <TiposClase tipos={datos.tipos} alCambiar={recargar} />
            </div>
          )}
          {admin && !sinTipos && editando && (
            <FormularioPlantilla
              key={editando === 'nueva' ? 'nueva' : editando.id}
              plantilla={editando === 'nueva' ? null : editando}
              tipos={datos.tipos}
              staff={datos.staff}
              alGuardar={alGuardar}
              alCancelar={() => setEditando(null)}
            />
          )}
          {admin && !sinTipos && !editando && (
            <Button className="h-11 self-start rounded-xl font-bold" onClick={() => setEditando('nueva')}>
              <Plus aria-hidden />
              {t('clases.nueva')}
            </Button>
          )}

          <div className="grid grid-cols-7 gap-1" role="group" aria-label={t('clases.dia')}>
            {DIAS.map((dia) => {
              const n = vigentes.filter((p) => p.dia_semana === dia).length
              return (
                <button
                  key={dia}
                  type="button"
                  aria-pressed={diaHorario === dia}
                  aria-label={`${nombreDia(dia)}: ${t('clases.cuantas', { count: n })}`}
                  onClick={() => setDiaHorario(dia)}
                  className={cn(
                    'flex flex-col items-center gap-0.5 rounded-xl border py-2 text-xs',
                    diaHorario === dia ? 'border-primary bg-primary text-primary-foreground' : 'bg-card',
                  )}
                >
                  <span className="capitalize">{nombreDia(dia).slice(0, 3)}</span>
                  <span className="text-base font-bold">{n}</span>
                </button>
              )
            })}
          </div>

          <section className="flex flex-col gap-2 rounded-2xl border bg-card p-4">
            <h2 className="titulo text-xl capitalize">{nombreDia(diaHorario)}</h2>
            {delDia.length === 0 && <p className="text-sm text-muted-foreground">{t('clases.diaLibre')}</p>}
            <ul className="flex flex-col divide-y">
              {delDia.map((p) => (
                <TarjetaClase
                  key={p.id}
                  plantilla={p}
                  tipos={datos.tipos}
                  staff={datos.staff}
                  hoy={hoy}
                  admin={admin}
                  alEditar={setEditando}
                  alCambiar={recargar}
                />
              ))}
            </ul>
          </section>

          {otras.length > 0 && (
            <details className="rounded-2xl border bg-card p-4">
              <summary className="cursor-pointer text-sm font-semibold">
                {t('clases.otrasTitulo')} ({otras.length})
              </summary>
              <p className="mt-2 text-sm text-muted-foreground">{t('clases.otrasDetalle')}</p>
              <ul className="mt-2 flex flex-col divide-y">
                {otras.map((p) => (
                  <TarjetaClase
                    key={p.id}
                    plantilla={p}
                    tipos={datos.tipos}
                    staff={datos.staff}
                    hoy={hoy}
                    admin={admin}
                    conDia
                    alEditar={(pl) => {
                      setDiaHorario(pl.dia_semana)
                      setEditando(pl)
                    }}
                    alCambiar={recargar}
                  />
                ))}
              </ul>
            </details>
          )}
        </div>
      )}

      {datos && pestana === 'ajustes' && (
        <div className="flex flex-col gap-6">
          <Feriados
            key={cerrarDia ? `${cerrarDia.fecha}:${cerrarDia.n}` : 'feriados'}
            admin={admin}
            fechaSugerida={cerrarDia?.fecha ?? null}
            recargas={recargas}
            alCambiar={recargar}
          />
          {admin && <ReglaNoShow />}
          {admin && (
            <div className="max-w-2xl">
              <TiposClase tipos={datos.tipos} alCambiar={recargar} />
            </div>
          )}
        </div>
      )}
    </div>
  )
}

type Sesion = {
  id: string
  fecha_local: string
  inicia_en: string
  termina_en: string
  tipo_clase_id: string
  coach_id: string | null
  cupo: number
  estado: string
  motivo_cancelacion: string | null
  modificada: boolean
  plantilla_id: string | null
}

const COLUMNAS_SESION =
  'id, fecha_local, inicia_en, termina_en, tipo_clase_id, coach_id, cupo, estado, motivo_cancelacion, modificada, plantilla_id'

/** "HH:MM" en la hora del gym, para un instante. */
const horaLocal = (instante: string) =>
  new Intl.DateTimeFormat('en-GB', { hour: '2-digit', minute: '2-digit', hourCycle: 'h23', timeZone: 'America/Costa_Rica' })
    .format(new Date(instante))

/**
 * Las sesiones de esta semana o la siguiente (F3-02): se crean solas cada día
 * desde el horario, 14 días adelante. Una sesión se abre para ver quién va
 * (F3-09) y para cambiarla, cancelarla o reactivarla (F3-03); el coach solo
 * cambia quién la da. Cualquier coach ve todas las clases del gym.
 */
function ProximasSesiones({
  tipos,
  staff,
  recargas,
  admin,
  alCerrarDia,
}: {
  tipos: TipoClase[]
  staff: Persona[]
  recargas: number
  admin: boolean
  alCerrarDia: (fecha: string) => void
}) {
  const { t } = useTranslation()
  const { gymId } = useMembresia()
  const [hoy] = useState(fechaHoy)
  const [semana, setSemana] = useState<0 | 1>(0)
  const [dia, setDia] = useState(hoy)
  const [sesiones, setSesiones] = useState<Sesion[] | null>(null)
  const [ocupados, setOcupados] = useState<Map<string, number>>(new Map())
  const [abierta, setAbierta] = useState<string | 'nueva' | null>(null)
  const [propias, setPropias] = useState(0)
  const [ahora] = useState(Date.now)
  // F3-08: los lugares cambian en vivo cuando alguien reserva o cancela.
  const avisos = useAvisosCupos(gymId)

  useEffect(() => {
    let vigente = true
    const desde = sumarDias(hoy, semana * 7)
    const hasta = sumarDias(hoy, semana * 7 + 6)
    Promise.all([
      supabase
        .from('sesiones')
        .select(COLUMNAS_SESION)
        .eq('gym_id', gymId)
        .gte('fecha_local', desde)
        .lte('fecha_local', hasta)
        .order('inicia_en'),
      supabase.rpc('cupos_sesiones', { p_gym_id: gymId, p_desde: desde, p_hasta: hasta }),
    ]).then(([s, c]) => {
      if (!vigente) return
      setSesiones(s.data ?? [])
      setOcupados(new Map((c.data ?? []).map((x) => [x.sesion_id, x.ocupados])))
    })
    return () => {
      vigente = false
    }
  }, [gymId, hoy, semana, recargas, propias, avisos])

  const alTerminar = (cambio: boolean) => {
    setAbierta(null)
    if (cambio) setPropias((n) => n + 1)
  }

  if (!sesiones) return null
  const dias = Array.from({ length: 7 }, (_, i) => sumarDias(hoy, semana * 7 + i))
  const delDia = sesiones.filter((s) => s.fecha_local === dia)
  const seleccionada = sesiones.find((s) => s.id === abierta)

  const cambiarSemana = (n: 0 | 1) => {
    setSemana(n)
    setDia(sumarDias(hoy, n * 7))
    setAbierta(null)
  }

  return (
    <section className="flex flex-col gap-4">
      <p className="text-sm text-muted-foreground">
        {t(admin ? 'clases.calendarioAyudaAdmin' : 'clases.calendarioAyudaCoach')}
      </p>

      <div className="grid grid-cols-2 gap-2" role="group" aria-label={t('clases.semana')}>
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
            {t(n === 0 ? 'clases.estaSemana' : 'clases.semanaSiguiente')}
          </button>
        ))}
      </div>

      <div className="grid grid-cols-7 gap-1" role="group" aria-label={t('clases.dia')}>
        {dias.map((fecha) => {
          const n = sesiones.filter((s) => s.fecha_local === fecha && s.estado !== 'cancelada').length
          return (
            <button
              key={fecha}
              type="button"
              aria-pressed={dia === fecha}
              aria-label={`${formatearDiaSemana(fecha)}: ${t('clases.cuantas', { count: n })}`}
              onClick={() => {
                setDia(fecha)
                setAbierta(null)
              }}
              className={cn(
                'flex flex-col items-center gap-0.5 rounded-xl border py-2 text-xs',
                dia === fecha ? 'border-primary bg-primary text-primary-foreground' : 'bg-card',
                n === 0 && dia !== fecha && 'opacity-60',
              )}
            >
              <span className="capitalize">{partesDia(fecha).dia}</span>
              <span className="text-base font-bold">{partesDia(fecha).numero}</span>
            </button>
          )
        })}
      </div>

      <section className="flex flex-col gap-2 rounded-2xl border bg-card p-4 text-sm">
        <div className="flex flex-wrap items-center justify-between gap-2">
          <h2 className="titulo text-xl first-letter:uppercase">{formatearDiaSemana(dia)}</h2>
          <span className="flex flex-wrap gap-1">
            {admin && abierta !== 'nueva' && (
              <Button variant="outline" className="h-9 rounded-xl" onClick={() => setAbierta('nueva')}>
                <Plus aria-hidden />
                {t('clases.especial')}
              </Button>
            )}
            {admin && delDia.some((s) => s.estado === 'programada' && Date.parse(s.inicia_en) > ahora) && (
              <Button variant="ghost" className="h-9 rounded-xl" onClick={() => alCerrarDia(dia)}>
                <CalendarX aria-hidden />
                {t('feriados.cerrarDia')}
              </Button>
            )}
          </span>
        </div>

        {abierta === 'nueva' && <EditorSesion tipos={tipos} staff={staff} admin hoy={hoy} alTerminar={alTerminar} />}

        {delDia.length === 0 && <p className="text-muted-foreground">{t('clases.sinProximas')}</p>}
        <ul className="flex flex-col divide-y">
          {delDia.map((s) => {
            const tipo = tipos.find((tc) => tc.id === s.tipo_clase_id)
            const coach = staff.find((p) => p.id === s.coach_id)
            const cancelada = s.estado === 'cancelada'
            const termino = Date.parse(s.termina_en) <= ahora
            const n = ocupados.get(s.id) ?? 0
            return (
              <li key={s.id} className="flex flex-col gap-2 py-1.5">
                <button
                  type="button"
                  disabled={termino}
                  aria-expanded={abierta === s.id}
                  onClick={() => setAbierta(abierta === s.id ? null : s.id)}
                  className={cn(
                    'flex w-full items-center gap-3 rounded-lg px-1.5 py-1.5 text-left enabled:hover:bg-background/60',
                    abierta === s.id && 'bg-background/60',
                    termino && 'opacity-60',
                  )}
                >
                  <span aria-hidden className="size-2.5 shrink-0 rounded-full" style={{ backgroundColor: tipo?.color }} />
                  <span className="w-14 shrink-0 font-semibold">{horaLocal(s.inicia_en)}</span>
                  <span className={cn('min-w-0 flex-1', cancelada && 'line-through opacity-70')}>
                    <span className="block truncate">{tipo?.nombre ?? '—'}</span>
                    <span className="block truncate text-muted-foreground">{coach?.nombre ?? t('clases.sinCoach')}</span>
                  </span>
                  {!cancelada && (
                    <span className={cn('shrink-0 text-muted-foreground', n >= s.cupo && 'font-semibold text-foreground')}>
                      {t('clases.ocupados', { n, cupo: s.cupo })}
                    </span>
                  )}
                  {!termino && (
                    <ChevronDown
                      aria-hidden
                      className={cn('size-4 shrink-0 text-muted-foreground transition-transform', abierta === s.id && 'rotate-180')}
                    />
                  )}
                </button>
                {cancelada && (
                  <p className="px-1.5 text-xs text-destructive">{t('clases.canceladaPor', { motivo: s.motivo_cancelacion })}</p>
                )}
                {!cancelada && (s.modificada || !s.plantilla_id) && (
                  <p className="px-1.5 text-xs text-info">{t(s.plantilla_id ? 'clases.cambiada' : 'clases.especialMarca')}</p>
                )}
                {seleccionada?.id === s.id && (
                  <>
                    <InscritosSesion
                      key={`inscritos-${s.id}`}
                      sesion={seleccionada}
                      avisos={avisos}
                      alCambiar={() => setPropias((x) => x + 1)}
                    />
                    {Date.parse(s.inicia_en) > ahora && (
                      <EditorSesion
                        key={s.id}
                        sesion={seleccionada}
                        tipos={tipos}
                        staff={staff}
                        admin={admin}
                        hoy={hoy}
                        alTerminar={alTerminar}
                      />
                    )}
                  </>
                )}
              </li>
            )
          })}
        </ul>
      </section>
    </section>
  )
}

/**
 * Cambiar una sesión (o crear una especial, sin `sesion`). El admin cambia
 * todo, la cancela o la reactiva; el coach solo cambia quién la da.
 */
function EditorSesion({
  sesion,
  tipos,
  staff,
  admin,
  hoy,
  alTerminar,
}: {
  sesion?: Sesion
  tipos: TipoClase[]
  staff: Persona[]
  admin: boolean
  hoy: string
  alTerminar: (cambio: boolean) => void
}) {
  const { t } = useTranslation()
  const { gymId } = useMembresia()
  const duracionActual = sesion
    ? Math.round((Date.parse(sesion.termina_en) - Date.parse(sesion.inicia_en)) / 60_000)
    : 60
  const [fecha, setFecha] = useState(sesion?.fecha_local ?? sumarDias(hoy, 1))
  const [hora, setHora] = useState(sesion ? horaLocal(sesion.inicia_en) : '06:00')
  const [duracion, setDuracion] = useState(String(duracionActual))
  const [tipoId, setTipoId] = useState(sesion?.tipo_clase_id ?? tipos.find((tc) => tc.activo)?.id ?? '')
  const [coachId, setCoachId] = useState(sesion?.coach_id ?? '')
  const [cupo, setCupo] = useState(String(sesion?.cupo ?? 15))
  const [motivo, setMotivo] = useState('')
  const [cancelando, setCancelando] = useState(false)
  const [ocupado, setOcupado] = useState(false)
  const [aviso, setAviso] = useState<'invalida' | 'error' | null>(null)
  const cancelada = sesion?.estado === 'cancelada'
  const opcionesTipo = tipos.filter((tc) => tc.activo || tc.id === sesion?.tipo_clase_id)

  async function correr(llamada: PromiseLike<{ error: { code: string } | null }>) {
    setOcupado(true)
    setAviso(null)
    const { error } = await llamada
    setOcupado(false)
    if (error) {
      setAviso(error.code === '22023' ? 'invalida' : 'error')
      return
    }
    alTerminar(true)
  }

  function guardar(evento: FormEvent) {
    evento.preventDefault()
    const coach = coachId || undefined
    if (!sesion) {
      void correr(
        supabase.rpc('crear_sesion', {
          p_gym_id: gymId,
          p_fecha: fecha,
          p_hora: hora,
          p_duracion_min: Number(duracion),
          p_tipo_clase_id: tipoId,
          p_cupo: Number(cupo),
          p_coach_id: coach,
        }),
      )
    } else if (admin) {
      void correr(
        supabase.rpc('modificar_sesion', {
          p_sesion_id: sesion.id,
          p_hora: hora,
          p_duracion_min: Number(duracion),
          p_tipo_clase_id: tipoId,
          p_cupo: Number(cupo),
          p_coach_id: coach,
        }),
      )
    } else {
      // Sin coach: la función recibe null.
      void correr(supabase.rpc('cambiar_coach_sesion', { p_sesion_id: sesion.id, p_coach_id: coachId || null! }))
    }
  }

  const selectorCoach = (
    <label className="flex flex-1 flex-col gap-1.5 text-sm font-semibold">
      {t('clases.coach')}
      <select
        value={coachId}
        onChange={(e) => setCoachId(e.target.value)}
        className="h-11 rounded-[10px] border bg-background px-3 text-[15px] font-normal"
      >
        <option value="">{t('clases.sinCoach')}</option>
        {staff.map((s) => (
          <option key={s.id} value={s.id}>
            {s.nombre}
          </option>
        ))}
      </select>
    </label>
  )

  return (
    <section className="flex max-w-2xl flex-col gap-4 rounded-2xl border bg-card p-5">
      <div className="flex flex-col gap-1">
        <h3 className="titulo text-xl">
          {sesion
            ? `${formatearFecha(new Date(sesion.inicia_en))} · ${formatearHora(new Date(sesion.inicia_en))}`
            : t('clases.especialTitulo')}
        </h3>
        <p className="text-sm text-muted-foreground">
          {t(!sesion ? 'clases.especialAyuda' : admin ? 'clases.sesionAyuda' : 'clases.sesionAyudaCoach')}
        </p>
      </div>

      {cancelada ? (
        <div className="flex flex-col gap-3">
          <p className="text-sm text-destructive">{t('clases.canceladaPor', { motivo: sesion?.motivo_cancelacion })}</p>
          <div className="flex flex-wrap gap-2">
            {admin && sesion && (
              <Button
                className="h-10 rounded-xl font-bold"
                disabled={ocupado}
                onClick={() => void correr(supabase.rpc('reactivar_sesion', { p_sesion_id: sesion.id }))}
              >
                <RotateCcw aria-hidden />
                {t('clases.reactivarSesion')}
              </Button>
            )}
            <Button variant="ghost" className="h-10 rounded-xl" onClick={() => alTerminar(false)}>
              {t('clases.cerrar')}
            </Button>
          </div>
        </div>
      ) : (
        <form onSubmit={guardar} className="flex flex-col gap-4">
          {admin ? (
            <>
              <div className="flex gap-3">
                {!sesion && (
                  <div className="flex-1">
                    <Campo
                      etiqueta={t('clases.fecha')}
                      type="date"
                      required
                      min={hoy}
                      max={sumarDias(hoy, 90)}
                      value={fecha}
                      onChange={(e) => setFecha(e.target.value)}
                    />
                  </div>
                )}
                <div className="flex-1">
                  <Campo
                    etiqueta={t('clases.hora')}
                    type="time"
                    step={300}
                    required
                    value={hora}
                    onChange={(e) => setHora(e.target.value)}
                  />
                </div>
                <div className="flex-1">
                  <Campo
                    etiqueta={t('clases.duracion')}
                    type="number"
                    inputMode="numeric"
                    min={DURACION.min}
                    max={DURACION.max}
                    step={5}
                    required
                    value={duracion}
                    onChange={(e) => setDuracion(e.target.value)}
                  />
                </div>
              </div>
              {/^\d{2}:\d{2}/.test(hora) && Number(duracion) > 0 && (
                <p role="status" className="-mt-2 text-sm font-semibold">
                  {t('clases.vistaHora', {
                    inicio: formatearHoraDelDia(hora),
                    fin: formatearHoraDelDia(sumarMinutos(hora, Number(duracion))),
                  })}
                </p>
              )}
              <div className="flex flex-col gap-3 sm:flex-row">
                <label className="flex flex-1 flex-col gap-1.5 text-sm font-semibold">
                  {t('clases.tipo')}
                  <select
                    value={tipoId}
                    onChange={(e) => setTipoId(e.target.value)}
                    className="h-11 rounded-[10px] border bg-background px-3 text-[15px] font-normal"
                  >
                    {opcionesTipo.map((tc) => (
                      <option key={tc.id} value={tc.id}>
                        {tc.nombre}
                      </option>
                    ))}
                  </select>
                </label>
                {selectorCoach}
              </div>
              <Campo
                etiqueta={t('clases.cupo')}
                type="number"
                inputMode="numeric"
                min={CUPO.min}
                max={CUPO.max}
                required
                value={cupo}
                onChange={(e) => setCupo(e.target.value)}
              />
            </>
          ) : (
            selectorCoach
          )}

          {aviso === 'invalida' && <Aviso tipo="error">{t('clases.sesionInvalida')}</Aviso>}
          {aviso === 'error' && <Aviso tipo="error">{t('clases.error')}</Aviso>}

          <div className="flex flex-wrap gap-2">
            <Button type="submit" className="h-10 rounded-xl font-bold" disabled={ocupado || !tipoId}>
              {t(ocupado ? 'auth.enviando' : sesion ? 'clases.guardar' : 'clases.crearEspecial')}
            </Button>
            {admin && sesion && !cancelando && (
              <Button type="button" variant="outline" className="h-10 rounded-xl" onClick={() => setCancelando(true)}>
                <Ban aria-hidden />
                {t('clases.cancelarSesion')}
              </Button>
            )}
            <Button type="button" variant="ghost" className="h-10 rounded-xl" onClick={() => alTerminar(false)}>
              {t('clases.cerrar')}
            </Button>
          </div>
        </form>
      )}

      {cancelando && sesion && !cancelada && (
        <form
          onSubmit={(e) => {
            e.preventDefault()
            void correr(supabase.rpc('cancelar_sesion', { p_sesion_id: sesion.id, p_motivo: motivo.trim() }))
          }}
          className="flex flex-col gap-3 rounded-xl border border-destructive p-4"
        >
          <Campo
            etiqueta={t('clases.motivo')}
            ayuda={t('clases.motivoAyuda')}
            required
            minLength={3}
            maxLength={300}
            placeholder={t('clases.motivoEjemplo')}
            value={motivo}
            onChange={(e) => setMotivo(e.target.value)}
          />
          <div className="flex flex-wrap gap-2">
            <Button
              type="submit"
              variant="destructive"
              className="h-10 rounded-xl font-bold"
              disabled={ocupado || motivo.trim().length < 3}
            >
              {t('clases.confirmarCancelar')}
            </Button>
            <Button type="button" variant="ghost" className="h-10 rounded-xl" onClick={() => setCancelando(false)}>
              {t('clases.noCancelar')}
            </Button>
          </div>
        </form>
      )}
    </section>
  )
}

type Feriado = { id: string; fecha: string; nombre: string }

/**
 * Feriados (F3-11): registrar uno cancela de un paso las clases de ese día, y
 * la generación diaria se salta esa fecha. Quitarlo devuelve las clases.
 */
function Feriados({
  admin,
  fechaSugerida,
  recargas,
  alCambiar,
}: {
  admin: boolean
  fechaSugerida: string | null
  recargas: number
  alCambiar: () => void
}) {
  const { t } = useTranslation()
  const { gymId } = useMembresia()
  const [hoy] = useState(fechaHoy)
  const [feriados, setFeriados] = useState<Feriado[]>([])
  const [fecha, setFecha] = useState(fechaSugerida ?? '')
  const [nombre, setNombre] = useState('')
  const [ocupado, setOcupado] = useState(false)
  const [aviso, setAviso] = useState<{ tipo: 'ok' | 'repetido' | 'invalido' | 'error'; n?: number } | null>(null)

  useEffect(() => {
    let vigente = true
    supabase
      .from('feriados')
      .select('id, fecha, nombre')
      .eq('gym_id', gymId)
      .gte('fecha', hoy)
      .order('fecha')
      .then(({ data }) => vigente && setFeriados(data ?? []))
    return () => {
      vigente = false
    }
  }, [gymId, hoy, recargas])

  async function registrar(evento: FormEvent) {
    evento.preventDefault()
    setOcupado(true)
    setAviso(null)
    const { data, error } = await supabase.rpc('registrar_feriado', {
      p_gym_id: gymId,
      p_fecha: fecha,
      p_nombre: nombre.trim(),
    })
    setOcupado(false)
    if (error) {
      setAviso({ tipo: error.code === '23505' ? 'repetido' : error.code === '22023' ? 'invalido' : 'error' })
      return
    }
    setNombre('')
    setFecha('')
    alCambiar()
    setAviso({ tipo: 'ok', n: data })
  }

  async function quitar(feriado: Feriado) {
    if (!window.confirm(t('feriados.confirmarQuitar', { nombre: feriado.nombre }))) return
    const { error } = await supabase.rpc('quitar_feriado', { p_feriado_id: feriado.id })
    if (error) {
      setAviso({ tipo: 'error' })
      return
    }
    alCambiar()
  }

  return (
    <section id="feriados" className="flex max-w-2xl scroll-mt-4 flex-col gap-3 rounded-2xl border bg-card p-5">
      <div className="flex flex-col gap-1">
        <h2 className="titulo text-2xl">{t('feriados.titulo')}</h2>
        <p className="text-sm text-muted-foreground">{t(admin ? 'feriados.detalleAdmin' : 'feriados.detalleCoach')}</p>
      </div>

      {feriados.length === 0 && <p className="text-sm text-muted-foreground">{t('feriados.ninguno')}</p>}
      {feriados.length > 0 && (
        <ul className="flex flex-col divide-y">
          {feriados.map((f) => (
            <li key={f.id} className="flex items-center justify-between gap-3 py-2.5 text-sm">
              <span>
                <span className="font-semibold">{f.nombre}</span>
                <span className="text-muted-foreground"> · {formatearDia(f.fecha)}</span>
              </span>
              {admin && (
                <Button variant="ghost" className="h-9 rounded-xl" onClick={() => void quitar(f)}>
                  <Trash2 aria-hidden />
                  {t('feriados.quitar')}
                </Button>
              )}
            </li>
          ))}
        </ul>
      )}

      {admin && (
        <form onSubmit={registrar} className="flex flex-col gap-3 sm:flex-row sm:items-end">
          <div className="sm:w-44">
            <Campo
              etiqueta={t('feriados.fecha')}
              type="date"
              required
              min={hoy}
              value={fecha}
              onChange={(e) => setFecha(e.target.value)}
            />
          </div>
          <div className="flex-1">
            <Campo
              etiqueta={t('feriados.nombre')}
              placeholder={t('feriados.nombreEjemplo')}
              required
              minLength={2}
              maxLength={60}
              autoFocus={fechaSugerida !== null}
              value={nombre}
              onChange={(e) => setNombre(e.target.value)}
            />
          </div>
          <Button type="submit" className="h-11 rounded-xl font-bold" disabled={ocupado || !fecha || nombre.trim().length < 2}>
            <CalendarX aria-hidden />
            {t(ocupado ? 'auth.enviando' : 'feriados.registrar')}
          </Button>
        </form>
      )}
      {admin && <p className="text-xs text-muted-foreground">{t('feriados.ayuda')}</p>}

      {aviso?.tipo === 'ok' && (
        <p role="status" className="text-sm text-exito">
          {t('feriados.listo', { count: aviso.n ?? 0 })}
        </p>
      )}
      {aviso?.tipo === 'repetido' && <Aviso tipo="error">{t('feriados.repetido')}</Aviso>}
      {aviso?.tipo === 'invalido' && <Aviso tipo="error">{t('feriados.invalido')}</Aviso>}
      {aviso?.tipo === 'error' && <Aviso tipo="error">{t('clases.error')}</Aviso>}
    </section>
  )
}

function TarjetaClase({
  plantilla: p,
  tipos,
  staff,
  hoy,
  admin,
  conDia = false,
  alEditar,
  alCambiar,
}: {
  plantilla: Plantilla
  tipos: TipoClase[]
  staff: Persona[]
  hoy: string
  admin: boolean
  conDia?: boolean
  alEditar: (p: Plantilla) => void
  alCambiar: () => void
}) {
  const { t } = useTranslation()
  const [aviso, setAviso] = useState<'repetida' | 'error' | null>(null)
  const tipo = tipos.find((tc) => tc.id === p.tipo_clase_id)
  const coach = staff.find((s) => s.id === p.coach_id)
  const terminada = p.vigente_hasta !== null && p.vigente_hasta < hoy

  async function cambiarActiva() {
    setAviso(null)
    const { error } = await supabase.from('plantillas_clase').update({ activa: !p.activa }).eq('id', p.id)
    if (error) {
      setAviso(error.code === '23P01' ? 'repetida' : 'error')
      return
    }
    alCambiar()
  }

  return (
    <li className={cn('flex flex-col gap-1 py-2.5 text-sm', !p.activa && 'opacity-70')}>
      <div className="flex flex-wrap items-center gap-x-3 gap-y-1">
        <span aria-hidden className="size-2.5 shrink-0 rounded-full" style={{ backgroundColor: tipo?.color }} />
        <span className="min-w-0 flex-1">
          <span className="font-semibold">
            {conDia && <span className="capitalize">{nombreDia(p.dia_semana)} · </span>}
            {formatearHoraDelDia(p.hora_inicio)}–{formatearHoraDelDia(sumarMinutos(p.hora_inicio, p.duracion_min))}
          </span>
          <span className="text-muted-foreground">
            {' · '}
            {tipo?.nombre ?? '—'} ·{' '}
            {coach ? coach.nombre : p.coach_id ? t('clases.coachNoDisponible') : t('clases.sinCoach')} ·{' '}
            {t('clases.cupoDe', { count: p.cupo })}
          </span>
        </span>
        {admin && (
          <span className="flex gap-1">
            {p.activa && !terminada && (
              <Button variant="ghost" className="h-9 rounded-lg px-2" onClick={() => alEditar(p)}>
                <Pencil aria-hidden />
                {t('clases.editar')}
              </Button>
            )}
            {!terminada && (
              <Button variant="ghost" className="h-9 rounded-lg px-2" onClick={() => void cambiarActiva()}>
                {p.activa ? <Power aria-hidden /> : <RotateCcw aria-hidden />}
                {t(p.activa ? 'clases.desactivar' : 'clases.reactivar')}
              </Button>
            )}
          </span>
        )}
      </div>
      {p.vigente_desde > hoy && (
        <span className="pl-5 text-info">{t('clases.empieza', { fecha: formatearDia(p.vigente_desde) })}</span>
      )}
      {p.vigente_hasta && (
        <span className={cn('pl-5', terminada ? 'text-muted-foreground' : 'text-alerta')}>
          {t(terminada ? 'clases.termino' : 'clases.termina', { fecha: formatearDia(p.vigente_hasta) })}
        </span>
      )}
      {!p.activa && <span className="pl-5 text-muted-foreground">{t('clases.desactivada')}</span>}
      {aviso === 'repetida' && <Aviso tipo="error">{t('clases.repetida')}</Aviso>}
      {aviso === 'error' && <Aviso tipo="error">{t('clases.error')}</Aviso>}
    </li>
  )
}

/**
 * Crear una clase (en uno o varios días a la vez, por ejemplo de lunes a
 * viernes a las 6 a. m.) o editar una existente.
 */
function FormularioPlantilla({
  plantilla,
  tipos,
  staff,
  alGuardar,
  alCancelar,
}: {
  plantilla: Plantilla | null
  tipos: TipoClase[]
  staff: Persona[]
  alGuardar: () => void
  alCancelar: () => void
}) {
  const { t } = useTranslation()
  const { gymId } = useMembresia()
  const [dias, setDias] = useState<number[]>(plantilla ? [plantilla.dia_semana] : [])
  const [hora, setHora] = useState(plantilla ? hhmm(plantilla.hora_inicio) : '06:00')
  const [duracion, setDuracion] = useState(String(plantilla?.duracion_min ?? 60))
  const [tipoId, setTipoId] = useState(plantilla?.tipo_clase_id ?? tipos.find((tc) => tc.activo)?.id ?? '')
  const [coachId, setCoachId] = useState(plantilla?.coach_id ?? '')
  const [cupo, setCupo] = useState(String(plantilla?.cupo ?? 15))
  const [desde, setDesde] = useState(plantilla?.vigente_desde ?? fechaHoy())
  const [hasta, setHasta] = useState(plantilla?.vigente_hasta ?? '')
  const [ocupado, setOcupado] = useState(false)
  const [aviso, setAviso] = useState<'repetida' | 'invalida' | 'sinDias' | 'error' | null>(null)

  // Los tipos y coaches que ya no están disponibles no se ofrecen, salvo el que ya tenía.
  const opcionesTipo = tipos.filter((tc) => tc.activo || tc.id === plantilla?.tipo_clase_id)
  const alternarDia = (dia: number) =>
    setDias(plantilla ? [dia] : dias.includes(dia) ? dias.filter((d) => d !== dia) : [...dias, dia].sort())

  async function guardar(evento: FormEvent) {
    evento.preventDefault()
    if (dias.length === 0) {
      setAviso('sinDias')
      return
    }
    setOcupado(true)
    setAviso(null)
    const datos = {
      tipo_clase_id: tipoId,
      coach_id: coachId || null,
      hora_inicio: hora,
      duracion_min: Number(duracion),
      cupo: Number(cupo),
      vigente_desde: desde,
      vigente_hasta: hasta || null,
    }
    const { error } = plantilla
      ? await supabase
          .from('plantillas_clase')
          .update({ ...datos, dia_semana: dias[0] })
          .eq('id', plantilla.id)
      : await supabase
          .from('plantillas_clase')
          .insert(dias.map((dia) => ({ ...datos, dia_semana: dia, gym_id: gymId })))
    setOcupado(false)
    if (error) {
      setAviso(error.code === '23P01' ? 'repetida' : error.code === '22023' ? 'invalida' : 'error')
      return
    }
    alGuardar()
  }

  return (
    <section className="flex max-w-2xl flex-col gap-4 rounded-2xl border bg-card p-5">
      <h2 className="titulo text-2xl">{t(plantilla ? 'clases.editarTitulo' : 'clases.nuevaTitulo')}</h2>
      <p className="text-sm text-muted-foreground">{t('clases.formularioAyuda')}</p>

      <form onSubmit={guardar} className="flex flex-col gap-4">
        <fieldset className="flex flex-col gap-2">
          <legend className="mb-1.5 text-sm font-semibold">{t(plantilla ? 'clases.dia' : 'clases.dias')}</legend>
          <div className="flex flex-wrap gap-2">
            {DIAS.map((dia) => (
              <button
                key={dia}
                type="button"
                aria-pressed={dias.includes(dia)}
                onClick={() => alternarDia(dia)}
                className={cn(
                  'h-9 rounded-full border px-3 text-sm capitalize',
                  dias.includes(dia) ? 'border-primary bg-primary text-primary-foreground' : 'text-muted-foreground',
                )}
              >
                {nombreDia(dia)}
              </button>
            ))}
          </div>
        </fieldset>

        <div className="flex gap-3">
          <div className="flex-1">
            <Campo
              etiqueta={t('clases.hora')}
              type="time"
              step={300}
              required
              value={hora}
              onChange={(e) => setHora(e.target.value)}
            />
          </div>
          <div className="flex-1">
            <Campo
              etiqueta={t('clases.duracion')}
              type="number"
              inputMode="numeric"
              min={DURACION.min}
              max={DURACION.max}
              step={5}
              required
              value={duracion}
              onChange={(e) => setDuracion(e.target.value)}
            />
          </div>
        </div>
        {/* La hora como la verá el atleta, para no confundir a. m. y p. m. */}
        {/^\d{2}:\d{2}/.test(hora) && Number(duracion) > 0 && (
          <p role="status" className="-mt-2 text-sm font-semibold">
            {t('clases.vistaHora', {
              inicio: formatearHoraDelDia(hora),
              fin: formatearHoraDelDia(sumarMinutos(hora, Number(duracion))),
            })}
          </p>
        )}

        <div className="flex flex-col gap-3 sm:flex-row">
          <label className="flex flex-1 flex-col gap-1.5 text-sm font-semibold">
            {t('clases.tipo')}
            <select
              value={tipoId}
              onChange={(e) => setTipoId(e.target.value)}
              className="h-11 rounded-[10px] border bg-background px-3 text-[15px] font-normal"
            >
              {opcionesTipo.map((tc) => (
                <option key={tc.id} value={tc.id}>
                  {tc.nombre}
                </option>
              ))}
            </select>
          </label>
          <label className="flex flex-1 flex-col gap-1.5 text-sm font-semibold">
            {t('clases.coach')}
            <select
              value={coachId}
              onChange={(e) => setCoachId(e.target.value)}
              className="h-11 rounded-[10px] border bg-background px-3 text-[15px] font-normal"
            >
              <option value="">{t('clases.sinCoach')}</option>
              {staff.map((s) => (
                <option key={s.id} value={s.id}>
                  {s.nombre}
                </option>
              ))}
              {plantilla?.coach_id && !staff.some((s) => s.id === plantilla.coach_id) && (
                <option value={plantilla.coach_id}>{t('clases.coachNoDisponible')}</option>
              )}
            </select>
          </label>
        </div>

        <Campo
          etiqueta={t('clases.cupo')}
          ayuda={t('clases.cupoAyuda')}
          type="number"
          inputMode="numeric"
          min={CUPO.min}
          max={CUPO.max}
          required
          value={cupo}
          onChange={(e) => setCupo(e.target.value)}
        />

        <div className="flex gap-3">
          <div className="flex-1">
            <Campo
              etiqueta={t('clases.desde')}
              type="date"
              required
              value={desde}
              onChange={(e) => setDesde(e.target.value)}
            />
          </div>
          <div className="flex-1">
            <Campo
              etiqueta={t('clases.hasta')}
              ayuda={t('clases.hastaAyuda')}
              type="date"
              min={desde}
              value={hasta}
              onChange={(e) => setHasta(e.target.value)}
            />
          </div>
        </div>

        {aviso === 'sinDias' && <Aviso tipo="error">{t('clases.sinDias')}</Aviso>}
        {aviso === 'repetida' && <Aviso tipo="error">{t('clases.repetida')}</Aviso>}
        {aviso === 'invalida' && <Aviso tipo="error">{t('clases.invalida')}</Aviso>}
        {aviso === 'error' && <Aviso tipo="error">{t('clases.error')}</Aviso>}

        <div className="flex flex-wrap gap-2">
          <Button type="submit" className="h-11 rounded-xl font-bold" disabled={ocupado || !tipoId}>
            {t(ocupado ? 'auth.enviando' : plantilla ? 'clases.guardar' : 'clases.crear', { count: dias.length })}
          </Button>
          <Button type="button" variant="ghost" className="h-11 rounded-xl" onClick={alCancelar}>
            {t('clases.cancelar')}
          </Button>
        </div>
      </form>
    </section>
  )
}
