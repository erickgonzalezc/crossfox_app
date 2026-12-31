import { ChevronDown } from 'lucide-react'
import { useEffect, useState } from 'react'
import { useTranslation } from 'react-i18next'
import { useSearchParams } from 'react-router'

import { Aviso, Campo } from '@/components/formulario'
import { formatearDia } from '@/i18n/formato'
import { supabase } from '@/lib/supabase'
import { cn } from '@/lib/utils'
import { filtrosAtletas, type FiltroAtletas } from '@/rutas/rutas'
import { useMembresia } from '@/sesion/contexto-membresia'

import { ChipEstado, MembresiaMiembro } from './membresia-miembro'
import { useMembresiasDelGym, type EstadoMembresia } from './membresias-del-gym'
import { NotasCoach } from './notas-coach'

type Atleta = {
  id: string
  nombre: string
  apellidos: string
  estado: string
  /** Solo el admin lo ve (miembros_con_correo). */
  correo?: string
}

type Filtro = FiltroAtletas
const FILTROS: Filtro[] = ['todos', 'por_vencer', 'vencida', 'sin_venir', 'sin_plan', 'activa', 'congelada']
/** ?filter=not-coming → 'sin_venir' (F0-15: la URL va en inglés). */
const filtroDeUrl = (valor: string | null): Filtro =>
  FILTROS.find((f) => filtrosAtletas[f] === valor) ?? 'todos'

/** F6-03: cuántos días sin venir cuentan como "dejó de venir" (el resumen usa los mismos). */
const DIAS_SIN_VENIR = 14

type SinVenir = { ultima_asistencia: string | null; dias_sin_venir: number; proxima_reserva: string | null }

const nombreCompleto = (a: Atleta) => `${a.nombre} ${a.apellidos}`.trim()

/** Sin tildes ni mayúsculas, para que "maria" encuentre a "María". */
const normalizar = (texto: string) =>
  texto
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase()

/**
 * /{gym}/admin/athletes (F6-02): los atletas del gym con el estado de su plan
 * (estado_membresias, F2-08) y filtros para encontrar a quién se le venció o
 * está por vencer. El admin abre una fila para renovar o registrar un pago;
 * el coach solo ve la lista, sin correos (RLS y miembros_con_correo).
 * El filtro "Sin venir" (F6-03) da quién tiene plan y no viene hace dos
 * semanas (atletas_sin_venir); el resumen de Gestión enlaza aquí con ?filter=.
 */
export function Atletas() {
  const { t } = useTranslation()
  const { gymId, roles } = useMembresia()
  const admin = roles.includes('admin')
  const [atletas, setAtletas] = useState<Atleta[] | null>(null)
  const [error, setError] = useState(false)
  const [parametros] = useSearchParams()
  const [filtro, setFiltro] = useState<Filtro>(() => filtroDeUrl(parametros.get('filter')))
  const [sinVenir, setSinVenir] = useState<Record<string, SinVenir>>({})
  const [busqueda, setBusqueda] = useState('')
  const [abierto, setAbierto] = useState<string | null>(null)
  const [recargas, setRecargas] = useState(0)
  const datos = useMembresiasDelGym(recargas)

  useEffect(() => {
    let vigente = true
    // El correo vive en auth.users: solo el admin lo lee, con esta función.
    const consulta = admin
      ? supabase.rpc('miembros_con_correo', { p_gym_id: gymId }).then(({ data, error }) => ({
          error,
          filas: ((data ?? []) as (Atleta & { roles: string[] })[]).filter((m) => m.roles.includes('atleta')),
        }))
      : supabase
          .from('miembros')
          .select('id, nombre, apellidos, estado')
          .eq('gym_id', gymId)
          .contains('roles', ['atleta'])
          .then(({ data, error }) => ({ error, filas: (data ?? []) as Atleta[] }))
    consulta.then(({ error, filas }) => {
      if (!vigente) return
      if (error) setError(true)
      else setAtletas(filas.filter((a) => a.estado !== 'inactivo'))
    })
    return () => {
      vigente = false
    }
  }, [gymId, admin, recargas])

  useEffect(() => {
    let vigente = true
    supabase.rpc('atletas_sin_venir', { p_gym_id: gymId, p_dias: DIAS_SIN_VENIR }).then(({ data }) => {
      if (vigente) setSinVenir(Object.fromEntries((data ?? []).map((fila) => [fila.miembro_id, fila])))
    })
    return () => {
      vigente = false
    }
  }, [gymId, recargas])

  if (error) return <Aviso tipo="error">{t('atletas.errorCarga')}</Aviso>

  const estadoDe = (a: Atleta): Exclude<Filtro, 'todos'> =>
    (datos.estados[a.id]?.estado as Exclude<Filtro, 'todos'> | undefined) ?? 'sin_plan'
  const termino = normalizar(busqueda.trim())
  const coinciden = (atletas ?? []).filter(
    (a) => !termino || normalizar(`${nombreCompleto(a)} ${a.correo ?? ''}`).includes(termino),
  )
  const entra = (a: Atleta, f: Filtro) => f === 'todos' || (f === 'sin_venir' ? a.id in sinVenir : estadoDe(a) === f)
  const cuenta = (f: Filtro) => coinciden.filter((a) => entra(a, f)).length
  const visibles = coinciden
    .filter((a) => entra(a, filtro))
    .sort((a, b) => {
      const ea = datos.estados[a.id]
      const eb = datos.estados[b.id]
      // Lo más urgente primero: el que vence antes, el que se venció hace menos.
      if (filtro === 'por_vencer') return (ea?.dias_restantes ?? 0) - (eb?.dias_restantes ?? 0)
      if (filtro === 'vencida') return (eb?.vencio_el ?? '').localeCompare(ea?.vencio_el ?? '')
      if (filtro === 'sin_venir') return sinVenir[b.id].dias_sin_venir - sinVenir[a.id].dias_sin_venir
      return nombreCompleto(a).localeCompare(nombreCompleto(b), 'es')
    })

  return (
    <div className="flex max-w-2xl flex-col gap-5">
      <div className="flex flex-col gap-1">
        <h1 className="titulo text-[34px]">{t('pantallas.atletas')}</h1>
        <p className="text-sm text-muted-foreground">{t(admin ? 'atletas.detalleAdmin' : 'atletas.detalleCoach')}</p>
      </div>

      <div className="flex flex-wrap gap-2" role="group" aria-label={t('atletas.filtrar')}>
        {FILTROS.map((f) => (
          <button
            key={f}
            type="button"
            aria-pressed={filtro === f}
            onClick={() => setFiltro(f)}
            className={cn(
              'h-9 rounded-full border px-3 text-sm font-semibold',
              filtro === f ? 'border-primary bg-primary text-primary-foreground' : 'text-muted-foreground',
            )}
          >
            {t(`atletas.filtros.${f}`)} ({cuenta(f)})
          </button>
        ))}
      </div>

      <Campo
        etiqueta={t('equipo.buscar')}
        type="search"
        placeholder={t(admin ? 'equipo.buscarEjemplo' : 'atletas.buscarEjemplo')}
        autoComplete="off"
        value={busqueda}
        onChange={(e) => setBusqueda(e.target.value)}
      />

      <section className="flex flex-col rounded-2xl border bg-card px-4 py-2">
        {atletas === null && <div className="h-24" aria-busy="true" />}
        {atletas && visibles.length === 0 && (
          <p className="py-3 text-sm text-muted-foreground">
            {termino ? t('equipo.sinResultados', { busqueda: busqueda.trim() }) : t(`atletas.nadie.${filtro}`)}
          </p>
        )}
        <ul className="flex flex-col divide-y">
          {visibles.map((a) => {
            const estado = datos.estados[a.id]
            const abierta = abierto === a.id
            const fila = (
              <>
                <span className="flex min-w-0 flex-1 flex-col">
                  <span className="truncate font-semibold">
                    {nombreCompleto(a) || t('equipo.sinNombre')}
                    {a.estado === 'pendiente' && (
                      <span className="ml-2 text-xs font-normal text-alerta">{t('equipo.estados.pendiente')}</span>
                    )}
                  </span>
                  <span className="truncate text-sm text-muted-foreground">
                    {filtro === 'sin_venir' ? (
                      <ResumenSinVenir fila={sinVenir[a.id]} />
                    ) : (
                      <ResumenEstado estado={estado} />
                    )}
                  </span>
                </span>
                {estado && <ChipEstado estado={estado} />}
              </>
            )
            return (
              <li key={a.id} className="flex flex-col gap-2 py-2">
                {/* Coach y admin abren al atleta: el admin ve su plan; los dos, las notas (F7-11). */}
                <button
                  type="button"
                  aria-expanded={abierta}
                  onClick={() => setAbierto(abierta ? null : a.id)}
                  className="flex w-full items-center gap-3 py-1.5 text-left"
                >
                  {fila}
                  <ChevronDown
                    aria-hidden
                    className={cn('size-5 shrink-0 text-muted-foreground transition-transform', abierta && 'rotate-180')}
                  />
                </button>
                {abierta && (
                  <div className="flex flex-col gap-2 pb-2">
                    {admin && a.correo && <span className="text-sm break-all text-muted-foreground">{a.correo}</span>}
                    {admin && (
                      <MembresiaMiembro
                        miembroId={a.id}
                        inactivo={false}
                        datos={datos}
                        alCambiar={() => setRecargas((r) => r + 1)}
                      />
                    )}
                    <NotasCoach miembroId={a.id} />
                  </div>
                )}
              </li>
            )
          })}
        </ul>
      </section>
    </div>
  )
}

/** F6-03: cuándo vino por última vez y, si ya reservó, para cuándo. */
function ResumenSinVenir({ fila }: { fila: SinVenir }) {
  const { t } = useTranslation()
  const partes = [
    fila.ultima_asistencia
      ? t('atletas.ultimaVez', { fecha: formatearDia(fila.ultima_asistencia), count: fila.dias_sin_venir })
      : t('atletas.nuncaVino'),
  ]
  if (fila.proxima_reserva) partes.push(t('atletas.yaReservo', { fecha: formatearDia(fila.proxima_reserva) }))
  return partes.join(' · ')
}

/** El plan en una línea: nombre, hasta cuándo y clases que quedan; cuándo venció; o "sin plan". */
function ResumenEstado({ estado }: { estado: EstadoMembresia | undefined }) {
  const { t } = useTranslation()
  if (!estado || estado.estado === 'sin_plan') return t('membresia.sinPlan')
  if (estado.estado === 'vencida') return t('membresia.vencio', { fecha: formatearDia(estado.vencio_el) })
  const partes = [estado.plan_nombre, t('membresia.hasta', { fecha: formatearDia(estado.fin) })]
  if (estado.clases_restantes != null) partes.push(t('atletas.clases', { count: estado.clases_restantes }))
  return partes.join(' · ')
}
