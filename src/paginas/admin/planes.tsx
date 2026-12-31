import { ChevronDown, Pencil, Plus, Power, RotateCcw } from 'lucide-react'
import { useEffect, useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'

import { AreaTexto, Aviso, BotonPrincipal, Campo } from '@/components/formulario'
import { Button } from '@/components/ui/button'
import { formatearMonto } from '@/i18n/formato'
import { supabase } from '@/lib/supabase'
import { cn } from '@/lib/utils'
import { useGym } from '@/rutas/contexto-gym'
import { rutasAdmin } from '@/rutas/rutas'
import { useMembresia } from '@/sesion/contexto-membresia'

import type { TipoClase } from './tipos-clase'

type TipoLimite = 'ilimitado' | 'por_semana' | 'paquete'
type Moneda = 'CRC' | 'USD'
const TIPOS_LIMITE: TipoLimite[] = ['ilimitado', 'por_semana', 'paquete']
const MONEDAS: Moneda[] = ['CRC', 'USD']
type Unidad = 'meses' | 'dias'
const UNIDADES: Unidad[] = ['meses', 'dias']
/** Topes de la base (migración 20261229001512_vigencia_en_meses). */
const MAXIMO_VIGENCIA: Record<Unidad, number> = { meses: 24, dias: 400 }
/** Topes de la base (migración 20261228220506_planes). */
const MAXIMO_CLASES: Record<Exclude<TipoLimite, 'ilimitado'>, number> = { por_semana: 14, paquete: 200 }

type Plan = {
  id: string
  nombre: string
  descripcion: string
  precio: number
  moneda: Moneda
  tipo_limite: TipoLimite
  clases_por_semana: number | null
  clases_paquete: number | null
  vigencia: number
  vigencia_unidad: Unidad
  activo: boolean
  /** Pase de visitante o clase suelta (F2-13): paquete en días; no cambia después de crearlo. */
  es_pase: boolean
  /** F4-10: incluye programación propia del atleta (Strong program); no cambia después de crearlo. */
  programa_personal: boolean
  /** Tipos de clase permitidos; vacío = todos. */
  tipos: string[]
}

const COLUMNAS_PLAN =
  'id, nombre, descripcion, precio, moneda, tipo_limite, clases_por_semana, clases_paquete, vigencia, vigencia_unidad, activo, es_pase, programa_personal, planes_tipos_clase(tipo_clase_id)'

/**
 * /{gym}/admin/plans (F2-02): el admin crea, edita, desactiva y reactiva
 * planes. El coach ve la lista sin editar. Un plan desactivado ya no lo ve el
 * atleta ni se puede asignar.
 *
 * F2-16: dos pestañas (Planes y Reglas), la lista en filas compactas que se
 * abren al tocarlas y los desactivados cerrados al final. Los tipos de clase
 * se manejan solo en Clases → Ajustes.
 */
const PESTANAS = ['planes', 'reglas'] as const
type Pestana = (typeof PESTANAS)[number]

export function Planes() {
  const { t } = useTranslation()
  const { gymId, roles } = useMembresia()
  const admin = roles.includes('admin')
  const [planes, setPlanes] = useState<Plan[] | null>(null)
  const [tipos, setTipos] = useState<TipoClase[]>([])
  const [errorCarga, setErrorCarga] = useState(false)
  const [editando, setEditando] = useState<Plan | 'nuevo' | null>(null)
  const [pestana, setPestana] = useState<Pestana>('planes')
  const [abierto, setAbierto] = useState<string | null>(null)
  const [recargas, setRecargas] = useState(0)
  const recargar = () => setRecargas((r) => r + 1)

  useEffect(() => {
    let vigente = true
    Promise.all([
      supabase.from('planes').select(COLUMNAS_PLAN).eq('gym_id', gymId).order('nombre'),
      supabase.from('tipos_clase').select('id, nombre, color, activo').eq('gym_id', gymId).order('nombre'),
    ]).then(([p, tc]) => {
      if (!vigente) return
      if (p.error || tc.error) {
        setErrorCarga(true)
        return
      }
      setPlanes(
        p.data.map(({ planes_tipos_clase, ...plan }) => ({
          ...plan,
          moneda: plan.moneda as Moneda,
          tipo_limite: plan.tipo_limite as TipoLimite,
          vigencia_unidad: plan.vigencia_unidad as Unidad,
          tipos: planes_tipos_clase.map((x) => x.tipo_clase_id),
        })),
      )
      setTipos(tc.data)
    })
    return () => {
      vigente = false
    }
  }, [gymId, recargas])

  const activos = planes?.filter((p) => p.activo) ?? []
  const desactivados = planes?.filter((p) => !p.activo) ?? []

  const alGuardar = () => {
    setEditando(null)
    recargar()
  }

  const fila = (p: Plan) => (
    <FilaPlan
      key={p.id}
      plan={p}
      tipos={tipos}
      admin={admin}
      abierta={abierto === p.id}
      alAbrir={() => setAbierto(abierto === p.id ? null : p.id)}
      alEditar={(plan) => {
        setAbierto(null)
        setEditando(plan)
      }}
      alCambiar={recargar}
    />
  )

  return (
    <div className="flex max-w-2xl flex-col gap-5">
      <div className="flex flex-col gap-1">
        <h1 className="titulo text-[34px]">{t('pantallas.planes')}</h1>
        <p className="text-sm text-muted-foreground">{t(admin ? 'planes.detalleAdmin' : 'planes.detalleCoach')}</p>
      </div>

      {admin && (
        <div className="grid grid-cols-2 gap-2" role="tablist" aria-label={t('pantallas.planes')}>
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
              {t(`planes.pestanas.${p}`)}
            </button>
          ))}
        </div>
      )}

      {errorCarga && <Aviso tipo="error">{t('planes.errorCarga')}</Aviso>}

      {pestana === 'planes' && (
        <>
          {admin &&
            (editando ? (
              <FormularioPlan
                key={editando === 'nuevo' ? 'nuevo' : editando.id}
                plan={editando === 'nuevo' ? null : editando}
                tipos={tipos}
                alGuardar={alGuardar}
                alCancelar={() => setEditando(null)}
              />
            ) : (
              <Button className="h-11 self-start rounded-xl font-bold" onClick={() => setEditando('nuevo')}>
                <Plus aria-hidden />
                {t('planes.nuevo')}
              </Button>
            ))}

          {planes === null && !errorCarga && <div className="h-24" aria-busy="true" />}
          {planes && activos.length === 0 && (
            <p className="rounded-2xl border bg-card p-5 text-sm text-muted-foreground">{t('planes.sinPlanes')}</p>
          )}
          {activos.length > 0 && <ul className="flex flex-col divide-y rounded-2xl border bg-card px-4">{activos.map(fila)}</ul>}

          {desactivados.length > 0 && (
            <details className="group rounded-2xl border bg-card px-4">
              <summary className="flex cursor-pointer list-none items-center gap-2 py-3 text-sm font-semibold">
                <span className="flex-1">{t('planes.desactivadosTitulo', { count: desactivados.length })}</span>
                <ChevronDown aria-hidden className="size-5 text-muted-foreground transition-transform group-open:rotate-180" />
              </summary>
              <p className="pb-1 text-sm text-muted-foreground">{t('planes.desactivadosDetalle')}</p>
              <ul className="flex flex-col divide-y">{desactivados.map(fila)}</ul>
            </details>
          )}
        </>
      )}

      {admin && pestana === 'reglas' && <Renovacion />}
    </div>
  )
}

/** "Clases ilimitadas · 1 mes", "3 clases por semana · 1 mes", "1 clase · 1 día" */
function useResumen() {
  const { t } = useTranslation()
  return (p: Pick<Plan, 'tipo_limite' | 'clases_por_semana' | 'clases_paquete' | 'vigencia' | 'vigencia_unidad'>) => {
    const limite =
      p.tipo_limite === 'ilimitado'
        ? t('planes.resumen.ilimitado')
        : p.tipo_limite === 'por_semana'
          ? t('planes.resumen.por_semana', { count: p.clases_por_semana ?? 0 })
          : t('planes.resumen.paquete', { count: p.clases_paquete ?? 0 })
    return `${limite} · ${t(`planes.resumen.${p.vigencia_unidad}`, { count: p.vigencia })}`
  }
}

function FilaPlan({
  plan,
  tipos,
  admin,
  abierta,
  alAbrir,
  alEditar,
  alCambiar,
}: {
  plan: Plan
  tipos: TipoClase[]
  admin: boolean
  abierta: boolean
  alAbrir: () => void
  alEditar: (plan: Plan) => void
  alCambiar: () => void
}) {
  const { t } = useTranslation()
  const resumen = useResumen()
  const [aviso, setAviso] = useState<'repetido' | 'error' | null>(null)
  const permitidos = tipos.filter((tc) => plan.tipos.includes(tc.id))

  async function cambiarActivo() {
    setAviso(null)
    const { error } = await supabase.from('planes').update({ activo: !plan.activo }).eq('id', plan.id)
    if (error) {
      setAviso(error.code === '23505' ? 'repetido' : 'error')
      return
    }
    alCambiar()
  }

  return (
    <li className={cn('flex flex-col', !plan.activo && 'opacity-70')}>
      <button
        type="button"
        aria-expanded={abierta}
        onClick={alAbrir}
        className="flex w-full items-center gap-3 py-3 text-left"
      >
        <span className="flex min-w-0 flex-1 flex-col">
          <span className="flex items-center gap-2 truncate font-semibold">
            {plan.nombre}
            {plan.es_pase && (
              <span className="rounded-full border border-info px-2 py-0.5 text-xs font-semibold text-info">
                {t('planes.pase')}
              </span>
            )}
            {plan.programa_personal && (
              <span className="rounded-full border border-primary px-2 py-0.5 text-xs font-semibold text-primary">
                {t('planes.programaPersonal')}
              </span>
            )}
          </span>
          <span className="truncate text-sm text-muted-foreground">{resumen(plan)}</span>
        </span>
        <span className="shrink-0 font-bold">{formatearMonto(plan.precio, plan.moneda)}</span>
        <ChevronDown
          aria-hidden
          className={cn('size-5 shrink-0 text-muted-foreground transition-transform', abierta && 'rotate-180')}
        />
      </button>

      {abierta && (
        <div className="flex flex-col gap-3 pb-4">
          {plan.descripcion && <p className="text-sm text-muted-foreground">{plan.descripcion}</p>}
          <div className="flex flex-wrap gap-2 text-xs">
            {permitidos.length === 0 ? (
              <span className="rounded-full border px-2.5 py-1 text-muted-foreground">{t('planes.todasLasClases')}</span>
            ) : (
              permitidos.map((tc) => (
                <span key={tc.id} className="flex items-center gap-1.5 rounded-full border px-2.5 py-1">
                  <span aria-hidden className="size-2 rounded-full" style={{ backgroundColor: tc.color }} />
                  {tc.nombre}
                </span>
              ))
            )}
          </div>
          {admin && (
            <div className="flex flex-wrap gap-2">
              {plan.activo && (
                <Button variant="outline" className="h-10 rounded-xl" onClick={() => alEditar(plan)}>
                  <Pencil aria-hidden />
                  {t('planes.editar')}
                </Button>
              )}
              <Button variant="ghost" className="h-10 rounded-xl" onClick={() => void cambiarActivo()}>
                {plan.activo ? <Power aria-hidden /> : <RotateCcw aria-hidden />}
                {t(plan.activo ? 'planes.desactivar' : 'planes.reactivar')}
              </Button>
            </div>
          )}
          {aviso === 'repetido' && <Aviso tipo="error">{t('planes.nombreRepetido')}</Aviso>}
          {aviso === 'error' && <Aviso tipo="error">{t('planes.error')}</Aviso>}
        </div>
      )}
    </li>
  )
}

function FormularioPlan({
  plan,
  tipos,
  alGuardar,
  alCancelar,
}: {
  plan: Plan | null
  tipos: TipoClase[]
  alGuardar: () => void
  alCancelar: () => void
}) {
  const { t } = useTranslation()
  const resumen = useResumen()
  const { gymId } = useMembresia()
  const gym = useGym()
  const [nombre, setNombre] = useState(plan?.nombre ?? '')
  const [descripcion, setDescripcion] = useState(plan?.descripcion ?? '')
  const [precio, setPrecio] = useState(plan ? String(plan.precio) : '')
  const [moneda, setMoneda] = useState<Moneda>(plan?.moneda ?? 'CRC')
  const [tipoLimite, setTipoLimite] = useState<TipoLimite>(plan?.tipo_limite ?? 'ilimitado')
  const [clases, setClases] = useState(String(plan?.clases_por_semana ?? plan?.clases_paquete ?? ''))
  const [vigencia, setVigencia] = useState(String(plan?.vigencia ?? 1))
  const [unidad, setUnidad] = useState<Unidad>(plan?.vigencia_unidad ?? 'meses')
  const [permitidos, setPermitidos] = useState<string[]>(plan?.tipos ?? [])
  const [esPase, setEsPase] = useState(plan?.es_pase ?? false)
  const [programa, setPrograma] = useState(plan?.programa_personal ?? false)
  const [ocupado, setOcupado] = useState(false)
  const [aviso, setAviso] = useState<'repetido' | 'error' | null>(null)

  // Los desactivados no se ofrecen, salvo que el plan ya los tenga.
  const opciones = tipos.filter((tc) => tc.activo || permitidos.includes(tc.id))
  const alternar = (id: string) =>
    setPermitidos(permitidos.includes(id) ? permitidos.filter((x) => x !== id) : [...permitidos, id])

  const numero = Number(clases)
  const vistaPrevia = resumen({
    tipo_limite: tipoLimite,
    clases_por_semana: tipoLimite === 'por_semana' ? numero : null,
    clases_paquete: tipoLimite === 'paquete' ? numero : null,
    vigencia: Number(vigencia) || 0,
    vigencia_unidad: unidad,
  })

  async function guardar(evento: FormEvent) {
    evento.preventDefault()
    setOcupado(true)
    setAviso(null)
    const datos = {
      nombre: nombre.trim(),
      descripcion: descripcion.trim(),
      precio: Number(precio),
      moneda,
      tipo_limite: tipoLimite,
      clases_por_semana: tipoLimite === 'por_semana' ? numero : null,
      clases_paquete: tipoLimite === 'paquete' ? numero : null,
      vigencia: Number(vigencia),
      vigencia_unidad: unidad,
    }

    let planId = plan?.id
    if (plan) {
      const { error } = await supabase.from('planes').update(datos).eq('id', plan.id)
      if (error) return fallo(error.code)
    } else {
      const { data, error } = await supabase
        .from('planes')
        .insert({ ...datos, gym_id: gymId, es_pase: esPase, programa_personal: !esPase && programa })
        .select('id')
        .single()
      if (error) return fallo(error.code)
      planId = data.id
    }

    const antes = plan?.tipos ?? []
    const quitar = antes.filter((id) => !permitidos.includes(id))
    const agregar = permitidos.filter((id) => !antes.includes(id))
    if (planId && quitar.length > 0) {
      const { error } = await supabase
        .from('planes_tipos_clase')
        .delete()
        .eq('plan_id', planId)
        .in('tipo_clase_id', quitar)
      if (error) return fallo(error.code)
    }
    if (planId && agregar.length > 0) {
      const { error } = await supabase
        .from('planes_tipos_clase')
        .insert(agregar.map((id) => ({ gym_id: gymId, plan_id: planId, tipo_clase_id: id })))
      if (error) return fallo(error.code)
    }

    setOcupado(false)
    alGuardar()
  }

  function fallo(codigo: string) {
    setOcupado(false)
    setAviso(codigo === '23505' ? 'repetido' : 'error')
  }

  return (
    <section className="flex flex-col gap-4 rounded-2xl border bg-card p-5">
      <h2 className="titulo text-2xl">{t(plan ? 'planes.editarTitulo' : 'planes.nuevoTitulo')}</h2>
      {plan && <p className="text-sm text-muted-foreground">{t('planes.editarAyuda')}</p>}

      <form onSubmit={guardar} className="flex flex-col gap-5">
        {/* Qué es: se elige al crear (un pase es un paquete de clases en días) y no cambia después. */}
        <fieldset className="flex flex-col gap-2">
          <legend className="mb-1.5 text-sm font-semibold">{t('planes.queEs')}</legend>
          <div className="grid grid-cols-2 gap-2">
            {[false, true].map((pase) => (
              <button
                key={String(pase)}
                type="button"
                aria-pressed={esPase === pase}
                disabled={plan !== null && esPase !== pase}
                onClick={() => {
                  setEsPase(pase)
                  if (pase) {
                    setTipoLimite('paquete')
                    setUnidad('dias')
                    if (!clases) setClases('1')
                  }
                }}
                className={cn(
                  'flex flex-col items-start gap-0.5 rounded-xl border px-3 py-2.5 text-left text-sm disabled:opacity-40',
                  esPase === pase ? 'border-primary bg-primary/10' : 'text-muted-foreground',
                )}
              >
                <span className="font-semibold text-foreground">{t(pase ? 'planes.tipoPase' : 'planes.tipoMembresia')}</span>
                <span className="text-xs">{t(pase ? 'planes.tipoPaseAyuda' : 'planes.tipoMembresiaAyuda')}</span>
              </button>
            ))}
          </div>
          {plan && <span className="text-xs text-muted-foreground">{t('planes.esPaseFijo')}</span>}
        </fieldset>

        <fieldset className="flex flex-col gap-3">
          <legend className="mb-1 titulo text-lg">{t('planes.bloqueDatos')}</legend>
          <Campo
            etiqueta={t('planes.nombre')}
            placeholder={t('planes.nombreEjemplo')}
            required
            maxLength={60}
            value={nombre}
            onChange={(e) => setNombre(e.target.value)}
          />
          <div className="flex gap-3">
            <div className="flex-1">
              <Campo
                etiqueta={t('planes.precio')}
                type="number"
                inputMode="decimal"
                min={0}
                step={moneda === 'CRC' ? 1 : 0.01}
                required
                value={precio}
                onChange={(e) => setPrecio(e.target.value)}
              />
            </div>
            <label className="flex flex-col gap-1.5 text-sm font-semibold">
              {t('planes.moneda')}
              <select
                value={moneda}
                onChange={(e) => setMoneda(e.target.value as Moneda)}
                className="h-11 rounded-[10px] border bg-background px-3 text-[15px] font-normal"
              >
                {MONEDAS.map((m) => (
                  <option key={m} value={m}>
                    {t(`planes.monedas.${m}`)}
                  </option>
                ))}
              </select>
            </label>
          </div>
          <AreaTexto
            etiqueta={t('planes.descripcion')}
            ayuda={t('planes.descripcionAyuda')}
            maxLength={300}
            value={descripcion}
            onChange={(e) => setDescripcion(e.target.value)}
          />
        </fieldset>

        <fieldset className="flex flex-col gap-3">
          <legend className="mb-1 titulo text-lg">{t('planes.bloqueIncluye')}</legend>
          {/* F4-10: como el pase, se elige al crear y no cambia después. */}
          {!esPase && (
            <label className="flex items-start gap-3 text-sm">
              <input
                type="checkbox"
                checked={programa}
                disabled={plan !== null}
                onChange={(e) => setPrograma(e.target.checked)}
                className="mt-0.5 size-5 shrink-0 accent-primary disabled:opacity-50"
              />
              <span>
                <span className="font-semibold">{t('planes.programaPersonalIncluye')}</span>
                <span className="block text-muted-foreground">
                  {t(plan ? 'planes.programaPersonalFijo' : 'planes.programaPersonalAyuda')}
                </span>
              </span>
            </label>
          )}
          {!esPase && (
            <div className="flex flex-col gap-2" role="radiogroup" aria-label={t('planes.limite')}>
              <span className="text-sm font-semibold">{t('planes.limite')}</span>
              <div className="grid grid-cols-3 gap-2">
                {TIPOS_LIMITE.map((tipo) => (
                  <button
                    key={tipo}
                    type="button"
                    role="radio"
                    aria-checked={tipoLimite === tipo}
                    onClick={() => setTipoLimite(tipo)}
                    className={cn(
                      'h-10 rounded-xl border px-2 text-sm font-semibold',
                      tipoLimite === tipo ? 'border-primary bg-primary text-primary-foreground' : 'text-muted-foreground',
                    )}
                  >
                    {t(`planes.limites.${tipo}`)}
                  </button>
                ))}
              </div>
              <span className="text-xs text-muted-foreground">{t(`planes.limitesAyuda.${tipoLimite}`)}</span>
            </div>
          )}

          <div className="flex gap-3">
            {tipoLimite !== 'ilimitado' && (
              <div className="flex-1">
                <Campo
                  etiqueta={t(tipoLimite === 'por_semana' ? 'planes.clasesPorSemana' : 'planes.clasesPaquete')}
                  type="number"
                  inputMode="numeric"
                  min={1}
                  max={MAXIMO_CLASES[tipoLimite]}
                  step={1}
                  required
                  value={clases}
                  onChange={(e) => setClases(e.target.value)}
                />
              </div>
            )}
            <div className="flex-1">
              <Campo
                etiqueta={t('planes.vigencia')}
                type="number"
                inputMode="numeric"
                min={1}
                max={MAXIMO_VIGENCIA[unidad]}
                step={1}
                required
                value={vigencia}
                onChange={(e) => setVigencia(e.target.value)}
              />
            </div>
            <label className="flex flex-col gap-1.5 text-sm font-semibold">
              {t('planes.unidad')}
              <select
                value={unidad}
                disabled={esPase}
                onChange={(e) => setUnidad(e.target.value as Unidad)}
                className="h-11 rounded-[10px] border bg-background px-3 text-[15px] font-normal"
              >
                {UNIDADES.map((u) => (
                  <option key={u} value={u}>
                    {t(`planes.unidades.${u}`)}
                  </option>
                ))}
              </select>
            </label>
          </div>
          <span className="-mt-1 text-xs text-muted-foreground">{t('planes.vigenciaAyuda')}</span>

          <div className="flex flex-col gap-2">
            <span className="text-sm font-semibold">{t('planes.tiposPermitidos')}</span>
            {opciones.length === 0 ? (
              <p className="text-sm text-muted-foreground">
                {t('planes.sinTiposClase')}{' '}
                <Link to={rutasAdmin.clases(gym.slug, 'ajustes')} className="font-semibold text-primary underline">
                  {t('planes.irATipos')}
                </Link>
              </p>
            ) : (
              <>
                <div className="flex flex-wrap gap-2">
                  {opciones.map((tc) => (
                    <button
                      key={tc.id}
                      type="button"
                      aria-pressed={permitidos.includes(tc.id)}
                      onClick={() => alternar(tc.id)}
                      className={cn(
                        'flex h-9 items-center gap-1.5 rounded-full border px-3 text-sm',
                        permitidos.includes(tc.id) ? 'border-primary bg-primary/10 font-semibold' : 'text-muted-foreground',
                      )}
                    >
                      <span aria-hidden className="size-2.5 rounded-full" style={{ backgroundColor: tc.color }} />
                      {tc.nombre}
                    </button>
                  ))}
                </div>
                <span className="text-xs text-muted-foreground">{t('planes.tiposPermitidosAyuda')}</span>
              </>
            )}
          </div>
        </fieldset>

        {aviso === 'repetido' && <Aviso tipo="error">{t('planes.nombreRepetido')}</Aviso>}
        {aviso === 'error' && <Aviso tipo="error">{t('planes.error')}</Aviso>}

        <div className="flex flex-col gap-2 border-t pt-4">
          <p className="text-sm">
            <span className="text-muted-foreground">{t('planes.vistaPrevia')} </span>
            <span className="font-semibold">
              {nombre.trim() || t('planes.sinNombre')} · {formatearMonto(Number(precio) || 0, moneda)} · {vistaPrevia}
            </span>
          </p>
          <BotonPrincipal type="submit" ocupado={ocupado} textoOcupado={t('auth.enviando')}>
            {t(plan ? 'planes.guardarCambios' : 'planes.crear')}
          </BotonPrincipal>
          <Button type="button" variant="ghost" className="h-11 rounded-xl" onClick={alCancelar}>
            {t('planes.cancelar')}
          </Button>
        </div>
      </form>
    </section>
  )
}

type ModoRenovacion = 'continua' | 'desde_pago'
const AVISO_POR_DEFECTO = 3
const CONGELAR_POR_DEFECTO = 30
const MODOS_RENOVACION: ModoRenovacion[] = ['continua', 'desde_pago']

/**
 * Qué pasa cuando alguien paga tarde (decisión del dueño del gym, 2026-12-28):
 * por defecto la mensualidad sigue desde el vencimiento. Se guarda en
 * gyms.configuracion.renovacion y la usa la base al asignar o aprobar.
 */
function Renovacion() {
  const { t } = useTranslation()
  const { gymId } = useMembresia()
  const [configuracion, setConfiguracion] = useState<Record<string, unknown> | null>(null)
  const [aviso, setAviso] = useState<'ok' | 'error' | null>(null)
  const [reglas, setReglas] = useState<{ aviso: string; congelar: string } | null>(null)
  const [avisoReglas, setAvisoReglas] = useState<'ok' | 'error' | null>(null)

  useEffect(() => {
    let vigente = true
    supabase
      .from('gyms')
      .select('configuracion')
      .eq('id', gymId)
      .single()
      .then(({ data }) => {
        if (!vigente || !data) return
        const config = data.configuracion as Record<string, unknown>
        setConfiguracion(config)
        setReglas({
          aviso: String(config.aviso_vencimiento_dias ?? AVISO_POR_DEFECTO),
          congelar: String(config.congelamiento_max_dias ?? CONGELAR_POR_DEFECTO),
        })
      })
    return () => {
      vigente = false
    }
  }, [gymId])

  if (!configuracion || !reglas) return null
  const modo: ModoRenovacion = configuracion.renovacion === 'desde_pago' ? 'desde_pago' : 'continua'

  async function cambiar(nuevo: ModoRenovacion) {
    if (!configuracion) return
    setAviso(null)
    const siguiente = { ...configuracion, renovacion: nuevo }
    const { error } = await supabase.from('gyms').update({ configuracion: siguiente }).eq('id', gymId)
    if (error) {
      setAviso('error')
      return
    }
    setConfiguracion(siguiente)
    setAviso('ok')
  }

  async function guardarReglas(evento: FormEvent) {
    evento.preventDefault()
    if (!configuracion || !reglas) return
    setAvisoReglas(null)
    const siguiente = {
      ...configuracion,
      aviso_vencimiento_dias: Number(reglas.aviso),
      congelamiento_max_dias: Number(reglas.congelar),
    }
    const { error } = await supabase.from('gyms').update({ configuracion: siguiente }).eq('id', gymId)
    if (error) {
      setAvisoReglas('error')
      return
    }
    setConfiguracion(siguiente)
    setAvisoReglas('ok')
  }

  return (
    <>
      <section className="flex flex-col gap-3 rounded-2xl border bg-card p-5">
        <div className="flex flex-col gap-1">
          <h2 className="titulo text-2xl">{t('planes.renovacionTitulo')}</h2>
          <p className="text-sm text-muted-foreground">{t('planes.renovacionDetalle')}</p>
        </div>
        <fieldset className="flex flex-col gap-2">
          <legend className="sr-only">{t('planes.renovacionTitulo')}</legend>
          {MODOS_RENOVACION.map((m) => (
            <label key={m} className="flex items-start gap-3 text-sm">
              <input
                type="radio"
                name="renovacion"
                checked={modo === m}
                onChange={() => void cambiar(m)}
                className="mt-0.5 size-5 shrink-0 accent-primary"
              />
              <span>
                <span className="font-semibold">{t(`planes.renovacion.${m}`)}</span>
                <span className="block text-muted-foreground">{t(`planes.renovacionAyuda.${m}`)}</span>
              </span>
            </label>
          ))}
        </fieldset>
        {aviso === 'ok' && <p className="text-sm text-exito">{t('equipo.guardado')}</p>}
        {aviso === 'error' && <Aviso tipo="error">{t('planes.error')}</Aviso>}
      </section>

      {/* Reglas de membresía (F2-08, F2-12): la base las lee de gyms.configuracion. */}
      <form onSubmit={guardarReglas} className="flex flex-col gap-3 rounded-2xl border bg-card p-5">
        <div className="flex flex-col gap-1">
          <h2 className="titulo text-2xl">{t('planes.reglasTitulo')}</h2>
          <p className="text-sm text-muted-foreground">{t('planes.reglasDetalle')}</p>
        </div>
        <Campo
          etiqueta={t('planes.avisoVencimiento')}
          ayuda={t('planes.avisoVencimientoAyuda')}
          type="number"
          inputMode="numeric"
          min={1}
          max={14}
          required
          value={reglas.aviso}
          onChange={(e) => {
            setReglas({ ...reglas, aviso: e.target.value })
            setAvisoReglas(null)
          }}
        />
        <Campo
          etiqueta={t('planes.congelamientoMax')}
          ayuda={t('planes.congelamientoMaxAyuda')}
          type="number"
          inputMode="numeric"
          min={0}
          max={180}
          required
          value={reglas.congelar}
          onChange={(e) => {
            setReglas({ ...reglas, congelar: e.target.value })
            setAvisoReglas(null)
          }}
        />
        <Button type="submit" className="h-10 w-fit rounded-xl font-bold">
          {t('planes.guardarReglas')}
        </Button>
        {avisoReglas === 'ok' && <p className="text-sm text-exito">{t('equipo.guardado')}</p>}
        {avisoReglas === 'error' && <Aviso tipo="error">{t('planes.error')}</Aviso>}
      </form>
    </>
  )
}
