import { ChevronLeft, ChevronRight, Medal, Pencil, Plus, Trash2 } from 'lucide-react'
import { useEffect, useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'
import { Link, useSearchParams } from 'react-router'

import { AreaTexto, Aviso, Campo } from '@/components/formulario'
import { Button } from '@/components/ui/button'
import { fechaHoy, formatearDia } from '@/i18n/formato'
import { supabase } from '@/lib/supabase'
import { cn } from '@/lib/utils'
import { CalculadoraPorcentajes } from '@/records/calculadora'
import { GraficoProgreso } from '@/records/grafico-progreso'
import {
  COLUMNAS_MARCA,
  convertir,
  formatearValor,
  mejorMarca,
  NOTAS_MARCA_MAX,
  nombreRepeticiones,
  REPETICIONES_COMUNES,
  unidadDe,
  VALOR_MAX,
  type Marca,
} from '@/records/records'
import { useGym } from '@/rutas/contexto-gym'
import { rutasAtleta } from '@/rutas/rutas'
import { useMembresia } from '@/sesion/contexto-membresia'
import { formatearTiempo, leerTiempo } from '@/wod/resultado'
import { useUnidadBox } from '@/wod/unidad-box'
import type { Medida, Unidad } from '@/wod/wod'

type Movimiento = { id: string; nombre: string; medida: string; activo: boolean }
type Datos = { movimientos: Movimiento[]; marcas: Marca[] }

/**
 * /{gym}/records (F7-04 y F7-09): los récords personales del atleta.
 *   Sin ?movement: los movimientos con marcas y su mejor marca.
 *   Con ?movement=<id>: el récord, el gráfico de progreso, las marcas y, si
 *   el movimiento es de peso, la calculadora de porcentajes del 1RM.
 * Solo los suyos: la base no le entrega los de otros atletas.
 */
export function MisRecords() {
  const { t } = useTranslation()
  const { gymId, id: miembroId } = useMembresia()
  const { slug } = useGym()
  const unidadBox = useUnidadBox(gymId)
  const [parametros, setParametros] = useSearchParams()
  const [datos, setDatos] = useState<Datos | null>(null)
  const [error, setError] = useState(false)
  const [recargas, setRecargas] = useState(0)
  const [anotando, setAnotando] = useState<Marca | 'nueva' | null>(null)

  useEffect(() => {
    let vigente = true
    Promise.all([
      supabase.from('movimientos').select('id, nombre, medida, activo').eq('gym_id', gymId).order('nombre'),
      supabase.from('records_personales').select(COLUMNAS_MARCA).eq('miembro_id', miembroId).order('fecha'),
    ]).then(([m, r]) => {
      if (!vigente) return
      if (m.error || r.error) return setError(true)
      setError(false)
      setDatos({ movimientos: m.data ?? [], marcas: r.data ?? [] })
    })
    return () => {
      vigente = false
    }
  }, [gymId, miembroId, recargas])

  const elegido = datos?.movimientos.find((m) => m.id === parametros.get('movement')) ?? null
  const abrir = (id: string | null) => {
    setAnotando(null)
    setParametros(id ? { movement: id } : {})
  }
  const guardado = (movimientoId: string) => {
    setAnotando(null)
    setRecargas((n) => n + 1)
    if (!elegido) setParametros({ movement: movimientoId })
  }

  return (
    <section className="mx-auto flex w-full max-w-md flex-col gap-5">
      {elegido ? (
        <button
          type="button"
          onClick={() => abrir(null)}
          className="-mb-2 flex items-center gap-1 self-start text-sm font-semibold text-muted-foreground hover:text-foreground"
        >
          <ChevronLeft className="size-4" aria-hidden />
          {t('records.titulo')}
        </button>
      ) : (
        <Link
          to={rutasAtleta.wod(slug)}
          className="-mb-2 flex items-center gap-1 self-start text-sm font-semibold text-muted-foreground hover:text-foreground"
        >
          <ChevronLeft className="size-4" aria-hidden />
          {t('pantallas.wod')}
        </Link>
      )}
      <div className="flex items-center justify-between gap-3">
        <h1 className="titulo text-[34px]">{elegido ? elegido.nombre : t('records.titulo')}</h1>
        {datos && !anotando && (
          <Button className="h-10 rounded-full" onClick={() => setAnotando('nueva')}>
            <Plus aria-hidden />
            {t('records.anotar')}
          </Button>
        )}
      </div>

      {error && <Aviso tipo="error">{t('records.errorCarga')}</Aviso>}
      {!datos && !error && <div className="h-64" aria-busy="true" />}

      {datos && anotando && (
        <FormularioMarca
          key={anotando === 'nueva' ? 'nueva' : anotando.id}
          movimientos={datos.movimientos}
          fijo={elegido}
          marca={anotando === 'nueva' ? null : anotando}
          unidadBox={unidadBox}
          onCancelar={() => setAnotando(null)}
          onGuardado={guardado}
        />
      )}

      {datos && !elegido && <ListaRecords datos={datos} unidadBox={unidadBox} onAbrir={abrir} />}
      {datos && elegido && (
        <DetalleMovimiento
          movimiento={elegido}
          marcas={datos.marcas.filter((m) => m.movimiento_id === elegido.id)}
          unidadBox={unidadBox}
          onEditar={setAnotando}
          onBorrado={() => setRecargas((n) => n + 1)}
        />
      )}
    </section>
  )
}

/** En la unidad del box, para comparar pesos anotados en kg y en lb. */
const enBox = (m: Marca, unidadBox: Unidad) => convertir(Number(m.valor), m.unidad, unidadBox)

/** La marca de referencia de un movimiento: en peso, el mejor 1RM o, si no hay, la de menos repeticiones. */
function referencia(movimiento: Movimiento, marcas: Marca[], unidadBox: Unidad) {
  const comparables = (lista: Marca[]) => lista.map((m) => ({ ...m, valor: enBox(m, unidadBox) }))
  if (movimiento.medida !== 'peso') return mejorMarca(movimiento.medida, comparables(marcas))
  const reps = Math.min(...marcas.map((m) => m.repeticiones ?? 1))
  return mejorMarca('peso', comparables(marcas.filter((m) => m.repeticiones === reps)))
}

function textoMarca(movimiento: Movimiento, valor: number, unidad: string, repeticiones: number | null) {
  const v = formatearValor(valor, unidad)
  return movimiento.medida === 'peso' && repeticiones ? `${nombreRepeticiones(repeticiones)} · ${v}` : v
}

function ListaRecords({
  datos,
  unidadBox,
  onAbrir,
}: {
  datos: Datos
  unidadBox: Unidad
  onAbrir: (id: string) => void
}) {
  const { t } = useTranslation()
  const conMarcas = datos.movimientos
    .map((mov) => ({ mov, marcas: datos.marcas.filter((m) => m.movimiento_id === mov.id) }))
    .filter((x) => x.marcas.length > 0)

  if (conMarcas.length === 0)
    return <p className="rounded-2xl border bg-card p-5 text-sm text-muted-foreground">{t('records.vacio')}</p>

  return (
    <ul className="flex flex-col gap-2">
      {conMarcas.map(({ mov, marcas }) => {
        const mejor = referencia(mov, marcas, unidadBox)
        const unidad = mov.medida === 'peso' ? unidadBox : unidadDe(mov.medida, unidadBox)
        return (
          <li key={mov.id}>
            <button
              type="button"
              onClick={() => onAbrir(mov.id)}
              className="flex w-full items-center gap-3 rounded-2xl border bg-card p-4 text-left hover:bg-accent"
            >
              <Medal aria-hidden className="size-5 shrink-0 text-primary" />
              <span className="flex flex-1 flex-col">
                <span className="font-semibold">{mov.nombre}</span>
                <span className="text-xs text-muted-foreground">
                  {t('records.marcas', { count: marcas.length })}
                  {mejor && ` · ${formatearDia(mejor.fecha)}`}
                </span>
              </span>
              {mejor && <span className="titulo text-lg">{textoMarca(mov, mejor.valor, unidad, mejor.repeticiones)}</span>}
              <ChevronRight aria-hidden className="size-4 text-muted-foreground" />
            </button>
          </li>
        )
      })}
    </ul>
  )
}

function DetalleMovimiento({
  movimiento,
  marcas,
  unidadBox,
  onEditar,
  onBorrado,
}: {
  movimiento: Movimiento
  marcas: Marca[]
  unidadBox: Unidad
  onEditar: (m: Marca) => void
  onBorrado: () => void
}) {
  const { t } = useTranslation()
  const esPeso = movimiento.medida === 'peso'
  const esquemas = esPeso ? [...new Set(marcas.map((m) => m.repeticiones ?? 1))].sort((a, b) => a - b) : []
  const [reps, setReps] = useState<number | null>(esquemas[0] ?? null)
  const repsVigente = reps !== null && esquemas.includes(reps) ? reps : (esquemas[0] ?? null)
  const unidad = esPeso ? unidadBox : unidadDe(movimiento.medida, unidadBox)

  const serie = marcas
    .filter((m) => !esPeso || m.repeticiones === repsVigente)
    .map((m) => ({ ...m, valor: enBox(m, unidadBox) }))
    .sort((a, b) => a.fecha.localeCompare(b.fecha))
  const mejor = mejorMarca(movimiento.medida, serie)
  const unoRm = esPeso ? mejorMarca('peso', marcas.filter((m) => m.repeticiones === 1).map((m) => ({ ...m, valor: enBox(m, unidadBox) }))) : null

  async function borrar(m: Marca) {
    if (!window.confirm(t('records.confirmarBorrar'))) return
    const { error } = await supabase.rpc('borrar_marca', { p_id: m.id })
    if (!error) onBorrado()
  }

  if (marcas.length === 0)
    return (
      <>
        <p className="rounded-2xl border bg-card p-5 text-sm text-muted-foreground">{t('records.sinMarcasMovimiento')}</p>
        {esPeso && <CalculadoraPorcentajes unoRm={null} unidad={unidadBox} />}
      </>
    )

  return (
    <>
      {esquemas.length > 1 && (
        <div className="flex flex-wrap gap-2" role="group" aria-label={t('records.repeticiones')}>
          {esquemas.map((n) => (
            <button
              key={n}
              type="button"
              aria-pressed={n === repsVigente}
              onClick={() => setReps(n)}
              className={cn(
                'h-9 rounded-full border px-4 text-sm',
                n === repsVigente ? 'border-primary bg-primary/10 font-semibold' : 'text-muted-foreground',
              )}
            >
              {nombreRepeticiones(n)}
            </button>
          ))}
        </div>
      )}

      {mejor && (
        <div className="flex flex-col gap-1 rounded-2xl border bg-card p-4">
          <span className="text-xs font-semibold tracking-wide text-muted-foreground uppercase">
            {esPeso && repsVigente ? t('records.prDe', { reps: nombreRepeticiones(repsVigente) }) : t('records.pr')}
          </span>
          <span className="titulo text-[40px] leading-none">{formatearValor(mejor.valor, unidad)}</span>
          <span className="text-sm text-muted-foreground">{formatearDia(mejor.fecha)}</span>
        </div>
      )}

      {serie.length > 0 && (
        <div className="rounded-2xl border bg-card p-4">
          <h2 className="mb-2 text-sm font-semibold">{t('records.progreso')}</h2>
          <GraficoProgreso
            puntos={serie}
            formatear={(v) => formatearValor(Math.round(v * 10) / 10, unidad)}
            record={mejor ? serie.indexOf(mejor) : -1}
          />
        </div>
      )}

      <div className="flex flex-col gap-1">
        <h2 className="text-sm font-semibold">{t('records.historial')}</h2>
        <ul className="flex flex-col rounded-2xl border bg-card px-4">
          {[...marcas]
            .sort((a, b) => b.fecha.localeCompare(a.fecha))
            .map((m) => (
              <li key={m.id} className="flex items-center gap-2 border-b py-2 last:border-b-0">
                <span className="flex flex-1 flex-col">
                  <span className="text-sm font-semibold">
                    {textoMarca(movimiento, Number(m.valor), m.unidad, m.repeticiones)}
                  </span>
                  <span className="text-xs text-muted-foreground">
                    {formatearDia(m.fecha)}
                    {m.notas && ` · ${m.notas}`}
                  </span>
                </span>
                <Button variant="ghost" className="size-9 p-0" aria-label={t('records.editar')} onClick={() => onEditar(m)}>
                  <Pencil aria-hidden />
                </Button>
                <Button variant="ghost" className="size-9 p-0" aria-label={t('records.borrar')} onClick={() => void borrar(m)}>
                  <Trash2 aria-hidden />
                </Button>
              </li>
            ))}
        </ul>
      </div>

      {esPeso && <CalculadoraPorcentajes key={unoRm?.id ?? 'sin'} unoRm={unoRm?.valor ?? null} unidad={unidadBox} />}
    </>
  )
}

function FormularioMarca({
  movimientos,
  fijo,
  marca,
  unidadBox,
  onCancelar,
  onGuardado,
}: {
  movimientos: Movimiento[]
  fijo: Movimiento | null
  marca: Marca | null
  unidadBox: Unidad
  onCancelar: () => void
  onGuardado: (movimientoId: string) => void
}) {
  const { t } = useTranslation()
  const [hoy] = useState(fechaHoy)
  const [movimientoId, setMovimientoId] = useState(marca?.movimiento_id ?? fijo?.id ?? '')
  const movimiento = movimientos.find((m) => m.id === movimientoId) ?? null
  const medida = movimiento?.medida ?? 'peso'
  const [repeticiones, setRepeticiones] = useState(String(marca?.repeticiones ?? 1))
  const [valor, setValor] = useState(
    marca ? (marca.unidad === 'seg' ? formatearTiempo(Math.round(Number(marca.valor))) : String(Number(marca.valor))) : '',
  )
  const [unidadPeso, setUnidadPeso] = useState<Unidad>(marca?.unidad === 'lb' ? 'lb' : marca?.unidad === 'kg' ? 'kg' : unidadBox)
  const [fecha, setFecha] = useState(marca?.fecha ?? hoy)
  const [notas, setNotas] = useState(marca?.notas ?? '')
  const [ocupado, setOcupado] = useState(false)
  const [aviso, setAviso] = useState<'movimiento' | 'fecha' | 'valor' | 'reps' | 'error' | null>(null)
  // Los activos para elegir; uno desactivado solo si ya es el de la marca.
  const opciones = movimientos.filter((m) => m.activo || m.id === movimientoId)

  async function guardar(e: FormEvent) {
    e.preventDefault()
    setAviso(null)
    if (!movimiento) return setAviso('movimiento')
    if (!fecha || fecha > hoy) return setAviso('fecha')
    const n = medida === 'tiempo' ? leerTiempo(valor) : Number(valor.replace(',', '.'))
    if (n == null || !Number.isFinite(n) || n <= 0 || n > VALOR_MAX) return setAviso('valor')
    const reps = medida === 'peso' ? Number.parseInt(repeticiones, 10) : null
    if (medida === 'peso' && (!reps || reps < 1 || reps > 50)) return setAviso('reps')

    setOcupado(true)
    const { error } = await supabase.rpc('guardar_marca', {
      p_movimiento_id: movimiento.id,
      p_fecha: fecha,
      p_repeticiones: reps,
      p_valor: n,
      p_unidad: unidadDe(medida, unidadPeso),
      p_notas: notas.trim(),
      p_id: marca?.id,
    })
    setOcupado(false)
    if (error) return setAviso('error')
    onGuardado(movimiento.id)
  }

  const etiquetaValor =
    medida === 'peso'
      ? t('records.valorPeso', { unidad: unidadPeso })
      : t(`records.valor.${medida as Exclude<Medida, 'peso'>}`)

  return (
    <form onSubmit={guardar} className="flex flex-col gap-3 rounded-2xl border bg-card p-4">
      <h2 className="titulo text-xl">{t(marca ? 'records.editarTitulo' : 'records.anotarTitulo')}</h2>

      {!fijo && (
        <label className="flex flex-col gap-1.5 text-sm font-semibold">
          {t('records.movimiento')}
          <select
            value={movimientoId}
            onChange={(e) => setMovimientoId(e.target.value)}
            className="h-11 rounded-[10px] border bg-background px-3 text-[15px] font-normal"
          >
            <option value="">{t('records.elegirMovimiento')}</option>
            {opciones.map((m) => (
              <option key={m.id} value={m.id}>
                {m.nombre} · {t(`movimientos.medidas.${m.medida as Medida}`)}
              </option>
            ))}
          </select>
        </label>
      )}

      {movimiento && medida === 'peso' && (
        <>
          <fieldset className="flex flex-col gap-1.5">
            <legend className="mb-1.5 text-sm font-semibold">{t('records.repeticiones')}</legend>
            <div className="flex flex-wrap gap-2">
              {REPETICIONES_COMUNES.map((n) => (
                <button
                  key={n}
                  type="button"
                  aria-pressed={repeticiones === String(n)}
                  onClick={() => setRepeticiones(String(n))}
                  className={cn(
                    'h-9 rounded-full border px-3 text-sm',
                    repeticiones === String(n) ? 'border-primary bg-primary/10 font-semibold' : 'text-muted-foreground',
                  )}
                >
                  {nombreRepeticiones(n)}
                </button>
              ))}
              <input
                type="number"
                inputMode="numeric"
                min={1}
                max={50}
                aria-label={t('records.otrasRepeticiones')}
                placeholder={t('records.otras')}
                value={REPETICIONES_COMUNES.some((n) => String(n) === repeticiones) ? '' : repeticiones}
                onChange={(e) => setRepeticiones(e.target.value)}
                className="h-9 w-20 rounded-full border bg-background px-3 text-sm"
              />
            </div>
          </fieldset>
          <div className="grid grid-cols-2 gap-2" role="group" aria-label={t('records.unidad')}>
            {(['kg', 'lb'] as const).map((u) => (
              <button
                key={u}
                type="button"
                aria-pressed={unidadPeso === u}
                onClick={() => setUnidadPeso(u)}
                className={cn(
                  'h-10 rounded-xl border text-sm',
                  unidadPeso === u ? 'border-primary bg-primary/10 font-semibold' : 'text-muted-foreground',
                )}
              >
                {u}
              </button>
            ))}
          </div>
        </>
      )}

      {movimiento && (
        <>
          <Campo
            etiqueta={etiquetaValor}
            ayuda={medida === 'tiempo' ? t('resultado.tiempoAyuda') : undefined}
            inputMode={medida === 'tiempo' ? 'numeric' : 'decimal'}
            type={medida === 'tiempo' ? 'text' : 'number'}
            step="any"
            min={0}
            placeholder={medida === 'tiempo' ? '7:45' : undefined}
            value={valor}
            onChange={(e) => setValor(e.target.value)}
          />
          <Campo
            etiqueta={t('records.fecha')}
            type="date"
            max={hoy}
            value={fecha}
            onChange={(e) => setFecha(e.target.value)}
          />
          <AreaTexto
            etiqueta={t('records.notas')}
            maxLength={NOTAS_MARCA_MAX}
            rows={2}
            value={notas}
            onChange={(e) => setNotas(e.target.value)}
          />
        </>
      )}

      {aviso && <Aviso tipo="error">{t(`records.aviso.${aviso}`)}</Aviso>}

      <div className="flex gap-2">
        <Button type="submit" className="h-11 flex-1 rounded-xl" disabled={ocupado || !movimiento} aria-busy={ocupado}>
          {t(ocupado ? 'records.guardando' : 'records.guardar')}
        </Button>
        <Button type="button" variant="outline" className="h-11 rounded-xl" onClick={onCancelar}>
          {t('records.cancelar')}
        </Button>
      </div>
    </form>
  )
}
