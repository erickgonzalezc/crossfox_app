import { Trash2 } from 'lucide-react'
import { useEffect, useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'

import { AreaTexto, Aviso, Campo } from '@/components/formulario'
import { Button } from '@/components/ui/button'
import { formatearDia } from '@/i18n/formato'
import { supabase } from '@/lib/supabase'
import { cn } from '@/lib/utils'
import { useMembresia } from '@/sesion/contexto-membresia'
import { ElegirMovimientos, type Elegido } from '@/wod/elegir-movimientos'
import {
  COLUMNAS_MOVIMIENTO,
  COLUMNAS_WOD,
  FORMATOS,
  PARTES,
  UNIDADES,
  movimientosDe,
  type Formato,
  type Movimiento,
  type Parte,
  type Unidad,
  type Wod,
} from '@/wod/wod'

export type Tipo = { id: string; nombre: string; color: string; activo: boolean }

/** F4-07: el ciclo que se está programando, con su primer y último día. */
export type CicloRango = { id: string; nombre: string; inicio: string; fin: string }

/** F4-10: el atleta de un WOD personal. */
export type AtletaPrograma = { id: string; nombre: string }

/** Topes de la base (migración 20261229220000_wods). */
const LARGO = { titulo: 120, texto: 4000, escala: 2000 }
const TIME_CAP = { min: 1, max: 180 }
/** Cuántos WOD anteriores se ofrecen para copiar. */
const MAX_ANTERIORES = 60

/**
 * El formulario del WOD (F4-02): crear, editar, duplicar (F4-05) o guardar en
 * la biblioteca (F4-07), con sus movimientos del catálogo (F4-06).
 *
 * F4-10: con atleta, es su WOD personal: sin tipo de clase ni ciclo. Un WOD
 * nuevo puede ser para las clases o para un atleta con programa personal: se
 * elige en "Para", en el mismo lugar que el tipo de clase.
 */
export function FormularioWod({
  wod,
  base,
  fecha: fechaInicial,
  tipos,
  usados,
  admin,
  unidadBox,
  biblioteca = false,
  ciclo = null,
  atleta: atletaInicial = null,
  atletasLibres = [],
  alTerminar,
}: {
  /** El WOD que se edita. */
  wod?: Wod
  /** F4-05: un WOD del que se copia todo para crear uno nuevo. */
  base?: Wod
  fecha: string
  tipos: Tipo[]
  /** Los tipos (o null = todas) que ya tienen WOD ese día. */
  usados: Set<string | null>
  admin: boolean
  /** La unidad de los pesos del box, para un WOD nuevo. */
  unidadBox: Unidad
  /** F4-07: un WOD de la biblioteca, sin fecha ni tipo de clase. */
  biblioteca?: boolean
  /** F4-07: si la fecha cae en este ciclo, el WOD queda en él. */
  ciclo?: CicloRango | null
  /** F4-10: el WOD personal de este atleta (en uno nuevo, el elegido al abrir). */
  atleta?: AtletaPrograma | null
  /** F4-10: los atletas con programa personal que todavía no tienen su WOD ese día. */
  atletasLibres?: AtletaPrograma[]
  /** Al guardar: la fecha del WOD y, si es personal, el id de su atleta. */
  alTerminar: (cambio: boolean, fecha?: string, atletaId?: string) => void
}) {
  const { t } = useTranslation()
  const { gymId } = useMembresia()
  const fuente = wod ?? base
  // F4-10: solo un WOD nuevo elige para quién es; uno guardado o una copia no
  // cambian de atleta (miembro_id no se edita).
  const eligeAtleta = !wod && !base
  const opcionesAtleta =
    atletaInicial && !atletasLibres.some((a) => a.id === atletaInicial.id) ? [atletaInicial, ...atletasLibres] : atletasLibres
  const [atletaId, setAtletaId] = useState(atletaInicial?.id ?? '')
  const atleta = opcionesAtleta.find((a) => a.id === atletaId) ?? null
  const atletaElegido = atleta?.id ?? null
  // Por defecto, "todas las clases" si está libre; si no, el primer tipo libre.
  const libre = (id: string | null) => !usados.has(id) || id === (wod?.tipo_clase_id ?? undefined)
  const tipoInicial =
    fuente?.tipo_clase_id ?? (libre(null) ? '' : (tipos.find((x) => x.activo && libre(x.id))?.id ?? ''))
  const [fecha, setFecha] = useState(wod?.fecha ?? fechaInicial)
  const [tipoId, setTipoId] = useState(tipoInicial)
  const [titulo, setTitulo] = useState(fuente?.titulo ?? '')
  const [formato, setFormato] = useState<Formato>((fuente?.formato as Formato) ?? 'for_time')
  const [timeCap, setTimeCap] = useState(fuente?.time_cap_min ? String(fuente.time_cap_min) : '')
  const [calentamiento, setCalentamiento] = useState(fuente?.calentamiento ?? '')
  const [fuerza, setFuerza] = useState(fuente?.fuerza_skill ?? '')
  const [descripcion, setDescripcion] = useState(fuente?.descripcion ?? '')
  const [rx, setRx] = useState(fuente?.rx ?? '')
  const [scaled, setScaled] = useState(fuente?.scaled ?? '')
  const [notas, setNotas] = useState(fuente?.notas ?? '')
  const [unidad, setUnidad] = useState<Unidad>((fuente?.unidad_peso as Unidad) ?? unidadBox)
  const [anteriores, setAnteriores] = useState<Wod[] | null>(null)
  const [movs, setMovs] = useState(() => elegidosDe(fuente))
  const [catalogo, setCatalogo] = useState<Movimiento[]>([])

  // F4-06: el catálogo de movimientos del gym.
  useEffect(() => {
    let vigente = true
    supabase
      .from('movimientos')
      .select(COLUMNAS_MOVIMIENTO)
      .eq('gym_id', gymId)
      .order('nombre')
      .then(({ data }) => vigente && setCatalogo(data ?? []))
    return () => {
      vigente = false
    }
  }, [gymId])

  const crearMovimiento = async (nombre: string) => {
    const { data, error: err } = await supabase
      .from('movimientos')
      .insert({ gym_id: gymId, nombre })
      .select(COLUMNAS_MOVIMIENTO)
      .single()
    if (err || !data) return null
    setCatalogo((c) => [...c, data].sort((a, b) => a.nombre.localeCompare(b.nombre)))
    return data
  }
  const cambiarParte = (parte: Parte) => (elegidos: Elegido[]) => setMovs((m) => ({ ...m, [parte]: elegidos }))

  // F4-05: para un WOD nuevo, los anteriores que se pueden reutilizar.
  useEffect(() => {
    if (wod || base) return
    let vigente = true
    // F4-10: los generales y, para un WOD personal, también los del mismo atleta.
    supabase
      .from('wods')
      .select(COLUMNAS_WOD)
      .eq('gym_id', gymId)
      .or(atletaElegido ? `miembro_id.is.null,miembro_id.eq.${atletaElegido}` : 'miembro_id.is.null')
      .order('fecha', { ascending: false })
      .limit(MAX_ANTERIORES)
      .then(({ data }) => vigente && setAnteriores(data ?? []))
    return () => {
      vigente = false
    }
  }, [gymId, wod, base, atletaElegido])

  const copiarDe = (id: string) => {
    const w = anteriores?.find((x) => x.id === id)
    if (!w) return
    setTitulo(w.titulo)
    setFormato(w.formato as Formato)
    setTimeCap(w.time_cap_min ? String(w.time_cap_min) : '')
    setCalentamiento(w.calentamiento)
    setFuerza(w.fuerza_skill)
    setDescripcion(w.descripcion)
    setRx(w.rx)
    setScaled(w.scaled)
    setNotas(w.notas)
    setUnidad(w.unidad_peso as Unidad)
    setMovs(elegidosDe(w))
  }
  const [ocupado, setOcupado] = useState(false)
  const [borrando, setBorrando] = useState(false)
  const [error, setError] = useState<string | null>(null)

  const guardar = (e: FormEvent) => {
    e.preventDefault()
    setOcupado(true)
    setError(null)
    const enCiclo = !biblioteca && !atleta && ciclo && fecha >= ciclo.inicio && fecha <= ciclo.fin
    const datos = {
      fecha: biblioteca ? null : fecha,
      tipo_clase_id: biblioteca || atleta ? null : tipoId || null,
      ...(enCiclo ? { ciclo_id: ciclo.id } : {}),
      titulo: titulo.trim(),
      formato,
      time_cap_min: timeCap ? Number(timeCap) : null,
      calentamiento,
      fuerza_skill: fuerza,
      descripcion,
      rx,
      scaled,
      notas,
      unidad_peso: unidad,
    }
    const peticion = wod
      ? supabase.from('wods').update(datos).eq('id', wod.id).select('id').single()
      : supabase
          .from('wods')
          .insert({ ...datos, gym_id: gymId, miembro_id: atleta?.id ?? null })
          .select('id')
          .single()
    peticion.then(async ({ data, error: err }) => {
      if (err || !data) {
        setOcupado(false)
        return setError(t(err?.code === '23505' ? (atleta ? 'programa.repetido' : 'editorWod.repetido') : 'editorWod.error'))
      }
      // F4-06: los movimientos se guardan aparte, todos juntos.
      const { error: errMovs } = await supabase.rpc('guardar_movimientos_wod', {
        p_wod_id: data.id,
        p_movimientos: PARTES.flatMap((parte) =>
          movs[parte].map((m) => ({ movimiento_id: m.movimiento_id, parte, prescripcion: m.prescripcion })),
        ),
      })
      setOcupado(false)
      if (errMovs) return setError(t('editorWod.errorMovimientos'))
      alTerminar(true, biblioteca ? undefined : fecha, atleta?.id)
    })
  }

  const borrar = () => {
    if (!wod) return
    setOcupado(true)
    supabase
      .from('wods')
      .delete()
      .eq('id', wod.id)
      .then(({ error: err }) => {
        setOcupado(false)
        if (err) setError(t('editorWod.error'))
        else alTerminar(true)
      })
  }

  return (
    <form onSubmit={guardar} className="flex flex-col gap-4 rounded-2xl border bg-card p-4">
      <h3 className="titulo text-xl">
        {atleta
          ? t(wod ? 'programa.editarTitulo' : 'programa.nuevoTitulo', { nombre: atleta.nombre })
          : t(
          biblioteca
            ? wod
              ? 'editorWod.editarBiblioteca'
              : 'editorWod.nuevoBiblioteca'
            : wod
              ? 'editorWod.editarTitulo'
              : base
                ? 'editorWod.copiaTitulo'
                : 'editorWod.nuevoTitulo',
        )}
      </h3>
      {atleta && <p className="text-sm text-muted-foreground">{t('programa.soloLoVe', { nombre: atleta.nombre })}</p>}
      {base && <p className="text-sm text-muted-foreground">{t('editorWod.copiaAyuda', { titulo: base.titulo })}</p>}

      {anteriores && anteriores.length > 0 && (
        <label className="flex flex-col gap-1.5 text-sm font-semibold">
          {t('editorWod.copiarDe')}
          <select
            defaultValue=""
            onChange={(e) => copiarDe(e.target.value)}
            className="h-11 rounded-[10px] border bg-background px-3 text-[15px] font-normal"
          >
            <option value="" disabled>
              {t('editorWod.elegirAnterior')}
            </option>
            {anteriores.map((w) => (
              <option key={w.id} value={w.id}>
                {w.fecha ? formatearDia(w.fecha) : t('editorWod.deBiblioteca')} · {w.titulo}
              </option>
            ))}
          </select>
          <span className="text-xs font-normal text-muted-foreground">{t('editorWod.copiarDeAyuda')}</span>
        </label>
      )}

      {ciclo && !biblioteca && !atleta && fecha >= ciclo.inicio && fecha <= ciclo.fin && (
        <p className="text-sm text-muted-foreground">{t('editorWod.enCiclo', { nombre: ciclo.nombre })}</p>
      )}
      {!biblioteca && (
      <div className="grid gap-3 sm:grid-cols-2">
        <Campo etiqueta={t('editorWod.fecha')} type="date" required value={fecha} onChange={(e) => setFecha(e.target.value)} />
        {(eligeAtleta || !atleta) && (
        <label className="flex flex-col gap-1.5 text-sm font-semibold">
          {t('editorWod.para')}
          <select
            value={atleta ? `atleta:${atleta.id}` : tipoId}
            onChange={(e) => {
              const v = e.target.value
              if (v.startsWith('atleta:')) return setAtletaId(v.slice('atleta:'.length))
              setAtletaId('')
              setTipoId(v)
            }}
            className="h-11 rounded-[10px] border bg-background px-3 text-[15px] font-normal"
          >
            <optgroup label={t('programa.grupoClases')}>
              <option value="" disabled={!libre(null) && fecha === fechaInicial}>
                {t('editorWod.todasLasClases')}
              </option>
              {tipos
                .filter((x) => x.activo || x.id === wod?.tipo_clase_id)
                .map((x) => (
                  <option key={x.id} value={x.id} disabled={!libre(x.id) && fecha === fechaInicial}>
                    {x.nombre}
                  </option>
                ))}
            </optgroup>
            {eligeAtleta && opcionesAtleta.length > 0 && (
              <optgroup label={t('programa.grupoProgramas')}>
                {opcionesAtleta.map((a) => (
                  <option key={a.id} value={`atleta:${a.id}`}>
                    {a.nombre}
                  </option>
                ))}
              </optgroup>
            )}
          </select>
        </label>
        )}
      </div>
      )}

      <Campo
        etiqueta={t('editorWod.titulo')}
        required
        maxLength={LARGO.titulo}
        placeholder={t('editorWod.tituloEjemplo')}
        value={titulo}
        onChange={(e) => setTitulo(e.target.value)}
      />

      <AreaTexto
        etiqueta={t('wod.calentamiento')}
        maxLength={LARGO.texto}
        value={calentamiento}
        onChange={(e) => setCalentamiento(e.target.value)}
      />
      <ElegirMovimientos
        etiqueta={t('editorWod.movimientosDe', { parte: t('wod.calentamiento') })}
        catalogo={catalogo}
        elegidos={movs.calentamiento}
        alCambiar={cambiarParte('calentamiento')}
        alCrear={crearMovimiento}
      />
      <AreaTexto
        etiqueta={t('wod.fuerzaSkill')}
        maxLength={LARGO.texto}
        placeholder={t('editorWod.fuerzaEjemplo')}
        value={fuerza}
        onChange={(e) => setFuerza(e.target.value)}
      />
      <ElegirMovimientos
        etiqueta={t('editorWod.movimientosDe', { parte: t('wod.fuerzaSkill') })}
        catalogo={catalogo}
        elegidos={movs.fuerza}
        alCambiar={cambiarParte('fuerza')}
        alCrear={crearMovimiento}
      />

      <fieldset className="flex flex-col gap-1.5">
        <legend className="mb-1.5 text-sm font-semibold">{t('editorWod.formato')}</legend>
        <div className="flex flex-wrap gap-2">
          {FORMATOS.map((f) => (
            <button
              key={f}
              type="button"
              aria-pressed={formato === f}
              onClick={() => setFormato(f)}
              className={cn(
                'h-9 rounded-full border px-3 text-sm',
                formato === f ? 'border-primary bg-primary text-primary-foreground' : 'text-muted-foreground',
              )}
            >
              {t(`wod.formato.${f}`)}
            </button>
          ))}
        </div>
      </fieldset>

      <fieldset className="flex flex-col gap-1.5">
        <legend className="mb-1.5 text-sm font-semibold">{t('editorWod.unidad')}</legend>
        <div className="flex flex-wrap gap-2">
          {UNIDADES.map((u) => (
            <button
              key={u}
              type="button"
              aria-pressed={unidad === u}
              onClick={() => setUnidad(u)}
              className={cn(
                'h-9 rounded-full border px-3 text-sm',
                unidad === u ? 'border-primary bg-primary text-primary-foreground' : 'text-muted-foreground',
              )}
            >
              {t(`editorWod.unidades.${u}`)}
            </button>
          ))}
        </div>
      </fieldset>

      <AreaTexto
        etiqueta={t('wod.elWod')}
        required
        rows={5}
        maxLength={LARGO.texto}
        placeholder={t('editorWod.wodEjemplo')}
        value={descripcion}
        onChange={(e) => setDescripcion(e.target.value)}
      />
      <ElegirMovimientos
        etiqueta={t('editorWod.movimientosDe', { parte: t('wod.elWod') })}
        catalogo={catalogo}
        elegidos={movs.wod}
        alCambiar={cambiarParte('wod')}
        alCrear={crearMovimiento}
      />
      <Campo
        etiqueta={t('editorWod.timeCap')}
        type="number"
        inputMode="numeric"
        min={TIME_CAP.min}
        max={TIME_CAP.max}
        ayuda={t('editorWod.timeCapAyuda')}
        value={timeCap}
        onChange={(e) => setTimeCap(e.target.value)}
      />

      <div className="grid gap-3 sm:grid-cols-2">
        <AreaTexto etiqueta={t('wod.rx')} maxLength={LARGO.escala} value={rx} onChange={(e) => setRx(e.target.value)} />
        <AreaTexto
          etiqueta={t('wod.scaled')}
          maxLength={LARGO.escala}
          value={scaled}
          onChange={(e) => setScaled(e.target.value)}
        />
      </div>
      <AreaTexto etiqueta={t('wod.notas')} maxLength={LARGO.escala} value={notas} onChange={(e) => setNotas(e.target.value)} />

      {error && <Aviso tipo="error">{error}</Aviso>}

      <div className="flex flex-wrap gap-2">
        <Button type="submit" className="h-11 rounded-xl font-bold" disabled={ocupado} aria-busy={ocupado}>
          {t('editorWod.guardar')}
        </Button>
        <Button type="button" variant="outline" className="h-11 rounded-xl" disabled={ocupado} onClick={() => alTerminar(false)}>
          {t('editorWod.cancelar')}
        </Button>
        {wod && admin && !borrando && (
          <Button type="button" variant="ghost" className="h-11 rounded-xl text-destructive" onClick={() => setBorrando(true)}>
            <Trash2 aria-hidden />
            {t('editorWod.borrar')}
          </Button>
        )}
      </div>
      {wod && admin && borrando && (
        <div className="flex flex-wrap items-center gap-2 rounded-xl border border-destructive p-3">
          <span className="flex-1 text-sm">{t('editorWod.confirmarBorrar', { titulo: wod.titulo })}</span>
          <Button type="button" variant="outline" className="h-9 rounded-lg" onClick={() => setBorrando(false)}>
            {t('inscritos.no')}
          </Button>
          <Button type="button" variant="destructive" className="h-9 rounded-lg" disabled={ocupado} onClick={borrar}>
            {t('editorWod.siBorrar')}
          </Button>
        </div>
      )}
    </form>
  )
}

/** Los movimientos de un WOD guardado, listos para el formulario. */
function elegidosDe(wod?: Wod): Record<Parte, Elegido[]> {
  const de = (parte: Parte) =>
    wod
      ? movimientosDe(wod, parte).map((m) => ({
          clave: `${parte}-${m.orden}`,
          movimiento_id: m.movimiento_id,
          nombre: m.movimientos?.nombre ?? '',
          prescripcion: m.prescripcion,
        }))
      : []
  return { calentamiento: de('calentamiento'), fuerza: de('fuerza'), wod: de('wod') }
}
