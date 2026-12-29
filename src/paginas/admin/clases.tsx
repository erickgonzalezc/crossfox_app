import { Pencil, Plus, Power, RotateCcw } from 'lucide-react'
import { useEffect, useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'

import { Aviso, Campo } from '@/components/formulario'
import { Button } from '@/components/ui/button'
import {
  fechaHoy,
  formatearDia,
  formatearFecha,
  formatearHora,
  formatearHoraDelDia,
  nombreDia,
  sumarMinutos,
} from '@/i18n/formato'
import { supabase } from '@/lib/supabase'
import { cn } from '@/lib/utils'
import { useMembresia } from '@/sesion/contexto-membresia'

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

/**
 * /{gym}/admin/clases (F3-01): el horario de la semana. Cada clase es una
 * plantilla que se repite cada semana; las sesiones de cada fecha se generan
 * desde aquí (F3-02). El admin crea, edita y desactiva; el coach lo ve.
 */
export function Clases() {
  const { t } = useTranslation()
  const { gymId, roles } = useMembresia()
  const admin = roles.includes('admin')
  const [hoy] = useState(fechaHoy)
  const [datos, setDatos] = useState<{ plantillas: Plantilla[]; tipos: TipoClase[]; staff: Persona[] } | null>(null)
  const [errorCarga, setErrorCarga] = useState(false)
  const [editando, setEditando] = useState<Plantilla | 'nueva' | null>(null)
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

  return (
    <div className="flex max-w-5xl flex-col gap-6">
      <div className="flex flex-col gap-1">
        <h1 className="titulo text-[34px]">{t('pantallas.clases')}</h1>
        <p className="text-sm text-muted-foreground">{t(admin ? 'clases.detalleAdmin' : 'clases.detalleCoach')}</p>
      </div>

      {errorCarga && <Aviso tipo="error">{t('clases.errorCarga')}</Aviso>}
      {!datos && !errorCarga && <div className="h-24" aria-busy="true" />}

      {datos && admin && (
        <>
          {datos.tipos.filter((tc) => tc.activo).length === 0 ? (
            <div className="flex max-w-2xl flex-col gap-3">
              <Aviso tipo="ok">{t('clases.sinTipos')}</Aviso>
              <TiposClase tipos={datos.tipos} alCambiar={recargar} />
            </div>
          ) : editando ? (
            <FormularioPlantilla
              key={editando === 'nueva' ? 'nueva' : editando.id}
              plantilla={editando === 'nueva' ? null : editando}
              tipos={datos.tipos}
              staff={datos.staff}
              alGuardar={alGuardar}
              alCancelar={() => setEditando(null)}
            />
          ) : (
            <Button className="h-11 self-start rounded-xl font-bold" onClick={() => setEditando('nueva')}>
              <Plus aria-hidden />
              {t('clases.nueva')}
            </Button>
          )}
        </>
      )}

      {datos && vigentes.length === 0 && (
        <p className="rounded-2xl border bg-card p-5 text-sm text-muted-foreground">{t('clases.sinClases')}</p>
      )}

      {datos && vigentes.length > 0 && (
        <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
          {DIAS.map((dia) => {
            const delDia = vigentes.filter((p) => p.dia_semana === dia)
            return (
              <section key={dia} className="flex flex-col gap-2 rounded-2xl border bg-card p-4">
                <h2 className="titulo text-xl capitalize">{nombreDia(dia)}</h2>
                {delDia.length === 0 && <p className="text-sm text-muted-foreground">{t('clases.diaLibre')}</p>}
                <ul className="flex flex-col gap-2">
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
            )
          })}
        </div>
      )}

      {datos && otras.length > 0 && (
        <section className="flex flex-col gap-3">
          <div className="flex flex-col gap-1">
            <h2 className="titulo text-2xl">{t('clases.otrasTitulo')}</h2>
            <p className="text-sm text-muted-foreground">{t('clases.otrasDetalle')}</p>
          </div>
          <ul className="grid gap-2 sm:grid-cols-2 lg:grid-cols-3">
            {otras.map((p) => (
              <TarjetaClase
                key={p.id}
                plantilla={p}
                tipos={datos.tipos}
                staff={datos.staff}
                hoy={hoy}
                admin={admin}
                conDia
                alEditar={setEditando}
                alCambiar={recargar}
              />
            ))}
          </ul>
        </section>
      )}

      {datos && vigentes.length > 0 && (
        <ProximasSesiones tipos={datos.tipos} staff={datos.staff} recargas={recargas} />
      )}

      {/* Con tipos ya creados, se manejan al final; sin ninguno, arriba. */}
      {datos && admin && datos.tipos.some((tc) => tc.activo) && (
        <div className="max-w-2xl">
          <TiposClase tipos={datos.tipos} alCambiar={recargar} />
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
}

/**
 * Las sesiones de los próximos 7 días (F3-02): se crean solas cada día desde
 * el horario, 14 días adelante. Aquí se ve que ya están.
 */
function ProximasSesiones({ tipos, staff, recargas }: { tipos: TipoClase[]; staff: Persona[]; recargas: number }) {
  const { t } = useTranslation()
  const { gymId } = useMembresia()
  const [sesiones, setSesiones] = useState<Sesion[] | null>(null)

  useEffect(() => {
    let vigente = true
    const hoy = fechaHoy()
    const [a, m, d] = hoy.split('-').map(Number)
    const hasta = new Date(Date.UTC(a, m - 1, d + 6)).toISOString().slice(0, 10)
    supabase
      .from('sesiones')
      .select('id, fecha_local, inicia_en, termina_en, tipo_clase_id, coach_id, cupo, estado')
      .eq('gym_id', gymId)
      .gte('fecha_local', hoy)
      .lte('fecha_local', hasta)
      .order('inicia_en')
      .then(({ data }) => vigente && setSesiones(data ?? []))
    return () => {
      vigente = false
    }
  }, [gymId, recargas])

  if (!sesiones) return null
  const fechas = [...new Set(sesiones.map((s) => s.fecha_local))]

  return (
    <section className="flex flex-col gap-3">
      <div className="flex flex-col gap-1">
        <h2 className="titulo text-2xl">{t('clases.proximasTitulo')}</h2>
        <p className="text-sm text-muted-foreground">{t('clases.proximasDetalle')}</p>
      </div>
      {fechas.length === 0 && <p className="text-sm text-muted-foreground">{t('clases.sinProximas')}</p>}
      <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
        {fechas.map((fecha) => {
          const delDia = sesiones.filter((s) => s.fecha_local === fecha)
          return (
            <section key={fecha} className="flex flex-col gap-1.5 rounded-2xl border bg-card p-4 text-sm">
              <h3 className="font-semibold capitalize">{formatearFecha(new Date(delDia[0].inicia_en))}</h3>
              <ul className="flex flex-col gap-1">
                {delDia.map((s) => {
                  const tipo = tipos.find((tc) => tc.id === s.tipo_clase_id)
                  const coach = staff.find((p) => p.id === s.coach_id)
                  return (
                    <li key={s.id} className={cn('flex items-center gap-2', s.estado === 'cancelada' && 'line-through opacity-60')}>
                      <span aria-hidden className="size-2 shrink-0 rounded-full" style={{ backgroundColor: tipo?.color }} />
                      <span>
                        {formatearHora(new Date(s.inicia_en))} · {tipo?.nombre ?? '—'}
                        <span className="text-muted-foreground">
                          {' · '}
                          {coach?.nombre ?? t('clases.sinCoach')} · {t('clases.cupoDe', { count: s.cupo })}
                        </span>
                      </span>
                    </li>
                  )
                })}
              </ul>
            </section>
          )
        })}
      </div>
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
    <li
      className={cn('flex flex-col gap-1.5 rounded-xl border bg-background/60 p-3 text-sm', !p.activa && 'opacity-70')}
      style={{ borderLeftColor: tipo?.color, borderLeftWidth: 4 }}
    >
      <span className="font-semibold">
        {conDia && <span className="capitalize">{nombreDia(p.dia_semana)} · </span>}
        {formatearHoraDelDia(p.hora_inicio)}–{formatearHoraDelDia(sumarMinutos(p.hora_inicio, p.duracion_min))}
      </span>
      <span>{tipo?.nombre ?? '—'}</span>
      <span className="text-muted-foreground">
        {coach ? coach.nombre : p.coach_id ? t('clases.coachNoDisponible') : t('clases.sinCoach')} ·{' '}
        {t('clases.cupoDe', { count: p.cupo })}
      </span>
      {p.vigente_desde > hoy && (
        <span className="text-info">{t('clases.empieza', { fecha: formatearDia(p.vigente_desde) })}</span>
      )}
      {p.vigente_hasta && (
        <span className={cn(terminada ? 'text-muted-foreground' : 'text-alerta')}>
          {t(terminada ? 'clases.termino' : 'clases.termina', { fecha: formatearDia(p.vigente_hasta) })}
        </span>
      )}
      {!p.activa && <span className="text-muted-foreground">{t('clases.desactivada')}</span>}
      {admin && (
        <span className="flex flex-wrap gap-1">
          {p.activa && !terminada && (
            <Button variant="ghost" className="h-8 rounded-lg px-2" onClick={() => alEditar(p)}>
              <Pencil aria-hidden />
              {t('clases.editar')}
            </Button>
          )}
          {!terminada && (
            <Button variant="ghost" className="h-8 rounded-lg px-2" onClick={() => void cambiarActiva()}>
              {p.activa ? <Power aria-hidden /> : <RotateCcw aria-hidden />}
              {t(p.activa ? 'clases.desactivar' : 'clases.reactivar')}
            </Button>
          )}
        </span>
      )}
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
