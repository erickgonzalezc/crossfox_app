import { ChevronLeft, ChevronRight, Plus, Repeat, Trash2 } from 'lucide-react'
import { useEffect, useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'
import { Link, useNavigate, useParams } from 'react-router'

import { AreaTexto, Aviso, Campo } from '@/components/formulario'
import { Button } from '@/components/ui/button'
import { diaDeLaSemana, fechaHoy, formatearDia, partesDia, sumarDias } from '@/i18n/formato'
import { supabase } from '@/lib/supabase'
import { cn } from '@/lib/utils'
import { useGym } from '@/rutas/contexto-gym'
import { rutasAdmin } from '@/rutas/rutas'
import { useMembresia } from '@/sesion/contexto-membresia'

type Ciclo = { id: string; nombre: string; inicio: string; semanas: number; objetivo: string }
const COLUMNAS_CICLO = 'id, nombre, inicio, semanas, objetivo'
const SEMANAS = { min: 1, max: 26 }

const finDe = (c: Pick<Ciclo, 'inicio' | 'semanas'>) => sumarDias(c.inicio, c.semanas * 7 - 1)
/** El lunes siguiente (o hoy, si es lunes). */
const proximoLunes = (hoy: string) => sumarDias(hoy, (8 - diaDeLaSemana(hoy)) % 7)
/** Días entre dos fechas YYYY-MM-DD. */
const diasEntre = (a: string, b: string) => Math.round((Date.parse(b) - Date.parse(a)) / 86_400_000)

/**
 * F4-07: los ciclos de programación, bloques de varias semanas (por ejemplo,
 * 6 semanas de fuerza) que empiezan un lunes. El staff los ve y los crea; el
 * atleta no (RLS).
 */
export function Ciclos() {
  const { t } = useTranslation()
  const { gymId } = useMembresia()
  const { slug } = useGym()
  const [hoy] = useState(fechaHoy)
  const [ciclos, setCiclos] = useState<Ciclo[] | null>(null)
  const [error, setError] = useState(false)
  const [creando, setCreando] = useState(false)

  useEffect(() => {
    let vigente = true
    supabase
      .from('ciclos_programacion')
      .select(COLUMNAS_CICLO)
      .eq('gym_id', gymId)
      .order('inicio', { ascending: false })
      .then(({ data, error: err }) => {
        if (!vigente) return
        if (err) setError(true)
        else setCiclos(data)
      })
    return () => {
      vigente = false
    }
  }, [gymId])

  if (error) return <Aviso tipo="error">{t('ciclos.errorCarga')}</Aviso>

  return (
    <section className="mx-auto flex w-full max-w-2xl flex-col gap-4">
      <Link
        to={rutasAdmin.wod(slug)}
        className="flex items-center gap-1 self-start text-sm text-muted-foreground hover:text-foreground"
      >
        <ChevronLeft aria-hidden className="size-4" />
        {t('movimientos.volver')}
      </Link>
      <div className="flex flex-col gap-1">
        <h1 className="titulo text-[34px]">{t('pantallas.ciclos')}</h1>
        <p className="text-sm text-muted-foreground">{t('ciclos.detalle')}</p>
      </div>

      {creando ? (
        <FormularioCiclo alTerminar={() => setCreando(false)} />
      ) : (
        <Button className="h-11 self-start rounded-xl font-bold" onClick={() => setCreando(true)}>
          <Plus aria-hidden />
          {t('ciclos.nuevo')}
        </Button>
      )}

      {ciclos && ciclos.length === 0 && (
        <p className="rounded-2xl border border-dashed p-5 text-sm text-muted-foreground">{t('ciclos.vacio')}</p>
      )}

      <ul className="flex flex-col gap-3">
        {(ciclos ?? []).map((c) => (
          <li key={c.id}>
            <Link
              to={rutasAdmin.ciclo(slug, c.id)}
              className="flex items-center justify-between gap-3 rounded-2xl border bg-card p-4 hover:border-primary"
            >
              <span className="flex flex-col gap-0.5">
                <span className="titulo text-xl">{c.nombre}</span>
                <span className="text-sm text-muted-foreground">
                  {t('ciclos.rango', { inicio: formatearDia(c.inicio), fin: formatearDia(finDe(c)), count: c.semanas })}
                </span>
                <span className="text-xs font-semibold text-primary"><EstadoCiclo ciclo={c} hoy={hoy} /></span>
              </span>
              <ChevronRight aria-hidden className="size-5 shrink-0 text-muted-foreground" />
            </Link>
          </li>
        ))}
      </ul>
    </section>
  )
}

/** Si el ciclo todavía no empieza, está en curso (y en qué semana) o terminó. */
function EstadoCiclo({ ciclo, hoy }: { ciclo: Ciclo; hoy: string }) {
  const { t } = useTranslation()
  if (hoy < ciclo.inicio) return t('ciclos.empieza', { fecha: formatearDia(ciclo.inicio) })
  if (hoy > finDe(ciclo)) return t('ciclos.termino')
  return t('ciclos.enCurso', { semana: Math.floor(diasEntre(ciclo.inicio, hoy) / 7) + 1, total: ciclo.semanas })
}

/** Crear un ciclo o editar uno (nombre, inicio, semanas, objetivo). */
function FormularioCiclo({ ciclo, alTerminar }: { ciclo?: Ciclo; alTerminar: (cambio: boolean) => void }) {
  const { t } = useTranslation()
  const { gymId } = useMembresia()
  const { slug } = useGym()
  const navegar = useNavigate()
  const [nombre, setNombre] = useState(ciclo?.nombre ?? '')
  const [inicio, setInicio] = useState(() => ciclo?.inicio ?? proximoLunes(fechaHoy()))
  const [semanas, setSemanas] = useState(String(ciclo?.semanas ?? 4))
  const [objetivo, setObjetivo] = useState(ciclo?.objetivo ?? '')
  const [ocupado, setOcupado] = useState(false)
  const [aviso, setAviso] = useState<'lunes' | 'error' | null>(null)

  async function guardar(evento: FormEvent) {
    evento.preventDefault()
    if (diaDeLaSemana(inicio) !== 1) return setAviso('lunes')
    setOcupado(true)
    setAviso(null)
    const datos = { nombre: nombre.trim(), inicio, semanas: Number(semanas), objetivo: objetivo.trim() }
    if (ciclo) {
      const { error } = await supabase.from('ciclos_programacion').update(datos).eq('id', ciclo.id)
      setOcupado(false)
      if (error) return setAviso('error')
      return alTerminar(true)
    }
    const { data, error } = await supabase
      .from('ciclos_programacion')
      .insert({ ...datos, gym_id: gymId })
      .select('id')
      .single()
    setOcupado(false)
    if (error || !data) return setAviso('error')
    navegar(rutasAdmin.ciclo(slug, data.id))
  }

  return (
    <form onSubmit={guardar} className="flex flex-col gap-3 rounded-2xl border bg-card p-5">
      <h2 className="titulo text-xl">{t(ciclo ? 'ciclos.editarTitulo' : 'ciclos.nuevoTitulo')}</h2>
      <Campo
        etiqueta={t('ciclos.nombre')}
        placeholder={t('ciclos.nombreEjemplo')}
        required
        maxLength={80}
        value={nombre}
        onChange={(e) => setNombre(e.target.value)}
      />
      <div className="grid grid-cols-2 gap-3">
        <Campo
          etiqueta={t('ciclos.inicio')}
          ayuda={t('ciclos.inicioAyuda')}
          type="date"
          required
          value={inicio}
          onChange={(e) => setInicio(e.target.value)}
        />
        <Campo
          etiqueta={t('ciclos.semanas')}
          type="number"
          inputMode="numeric"
          min={SEMANAS.min}
          max={SEMANAS.max}
          required
          value={semanas}
          onChange={(e) => setSemanas(e.target.value)}
        />
      </div>
      <AreaTexto
        etiqueta={t('ciclos.objetivo')}
        placeholder={t('ciclos.objetivoEjemplo')}
        maxLength={1000}
        value={objetivo}
        onChange={(e) => setObjetivo(e.target.value)}
      />
      {aviso === 'lunes' && <Aviso tipo="error">{t('ciclos.debeSerLunes')}</Aviso>}
      {aviso === 'error' && <Aviso tipo="error">{t('editorWod.error')}</Aviso>}
      <div className="flex flex-wrap gap-2">
        <Button type="submit" className="h-11 rounded-xl font-bold" disabled={ocupado}>
          {t(ciclo ? 'editorWod.guardar' : 'ciclos.crear')}
        </Button>
        <Button type="button" variant="outline" className="h-11 rounded-xl" onClick={() => alTerminar(false)}>
          {t('editorWod.cancelar')}
        </Button>
      </div>
    </form>
  )
}

type WodCorto = { id: string; fecha: string | null; tipo_clase_id: string | null; ciclo_id: string | null; titulo: string }

/**
 * Un ciclo, semana por semana. Cada día abre el editor en esa fecha con el
 * ciclo, así los WOD nuevos quedan en él. Desde aquí se usa un WOD de la
 * biblioteca en un día y se repite una semana en las siguientes, de una vez.
 */
export function DetalleCiclo() {
  const { t } = useTranslation()
  const { id = '' } = useParams()
  const { gymId, roles } = useMembresia()
  const admin = roles.includes('admin')
  const { slug } = useGym()
  const navegar = useNavigate()
  const [hoy] = useState(fechaHoy)
  const [ciclo, setCiclo] = useState<Ciclo | null | undefined>(undefined)
  const [wods, setWods] = useState<WodCorto[]>([])
  const [biblioteca, setBiblioteca] = useState<WodCorto[]>([])
  const [tipos, setTipos] = useState<{ id: string; nombre: string }[]>([])
  const [recargas, setRecargas] = useState(0)
  const [editando, setEditando] = useState(false)
  const [borrando, setBorrando] = useState(false)
  const [ocupado, setOcupado] = useState(false)
  const [resultado, setResultado] = useState<{ copiados: number; ocupados: number } | 'error' | null>(null)

  useEffect(() => {
    let vigente = true
    supabase
      .from('ciclos_programacion')
      .select(COLUMNAS_CICLO)
      .eq('id', id)
      .maybeSingle()
      .then(({ data }) => vigente && setCiclo(data))
    supabase
      .from('tipos_clase')
      .select('id, nombre')
      .eq('gym_id', gymId)
      .then(({ data }) => vigente && setTipos(data ?? []))
    supabase
      .from('wods')
      .select('id, fecha, tipo_clase_id, ciclo_id, titulo')
      .eq('gym_id', gymId)
      .is('fecha', null)
      .order('titulo')
      .then(({ data }) => vigente && setBiblioteca(data ?? []))
    return () => {
      vigente = false
    }
  }, [id, gymId, recargas])

  useEffect(() => {
    if (!ciclo) return
    let vigente = true
    supabase
      .from('wods')
      .select('id, fecha, tipo_clase_id, ciclo_id, titulo')
      .eq('gym_id', gymId)
      .is('miembro_id', null) // F4-10: los programas personales no son del ciclo
      .gte('fecha', ciclo.inicio)
      .lte('fecha', finDe(ciclo))
      .then(({ data }) => vigente && setWods(data ?? []))
    return () => {
      vigente = false
    }
  }, [ciclo, gymId])

  if (ciclo === undefined) return <div className="h-40" aria-busy="true" />
  if (ciclo === null) return <Aviso tipo="error">{t('ciclos.noExiste')}</Aviso>

  const nombreTipo = (tipo: string | null) =>
    tipo ? (tipos.find((x) => x.id === tipo)?.nombre ?? '—') : t('editorWod.todasLasClases')
  const semanas = Array.from({ length: ciclo.semanas }, (_, k) => sumarDias(ciclo.inicio, k * 7))

  /** Copia cada WOD del ciclo de la semana k a las semanas siguientes. */
  const repetir = async (k: number) => {
    setOcupado(true)
    setResultado(null)
    const lunes = semanas[k]
    const deLaSemana = wods.filter((w) => w.ciclo_id === ciclo.id && w.fecha && w.fecha >= lunes && w.fecha <= sumarDias(lunes, 6))
    let copiados = 0
    let ocupados = 0
    for (const w of deLaSemana) {
      for (let j = k + 1; j < ciclo.semanas; j++) {
        const { error } = await supabase.rpc('copiar_wod', {
          p_wod_id: w.id,
          p_fecha: sumarDias(w.fecha as string, (j - k) * 7),
          p_ciclo_id: ciclo.id,
        })
        if (!error) copiados++
        else if (error.code === '23505') ocupados++
        else {
          setOcupado(false)
          setResultado('error')
          return setRecargas((n) => n + 1)
        }
      }
    }
    setOcupado(false)
    setResultado({ copiados, ocupados })
    setRecargas((n) => n + 1)
  }

  const borrar = async () => {
    setOcupado(true)
    const { error } = await supabase.from('ciclos_programacion').delete().eq('id', ciclo.id)
    setOcupado(false)
    if (error) return setResultado('error')
    navegar(rutasAdmin.ciclos(slug))
  }

  return (
    <section className="mx-auto flex w-full max-w-2xl flex-col gap-4">
      <Link
        to={rutasAdmin.ciclos(slug)}
        className="flex items-center gap-1 self-start text-sm text-muted-foreground hover:text-foreground"
      >
        <ChevronLeft aria-hidden className="size-4" />
        {t('ciclos.volver')}
      </Link>

      {editando ? (
        <FormularioCiclo
          ciclo={ciclo}
          alTerminar={(cambio) => {
            setEditando(false)
            if (cambio) setRecargas((n) => n + 1)
          }}
        />
      ) : (
        <div className="flex flex-col gap-1">
          <h1 className="titulo text-[34px]">{ciclo.nombre}</h1>
          <p className="text-sm text-muted-foreground">
            {t('ciclos.rango', { inicio: formatearDia(ciclo.inicio), fin: formatearDia(finDe(ciclo)), count: ciclo.semanas })}
            {' · '}
            <EstadoCiclo ciclo={ciclo} hoy={hoy} />
          </p>
          {ciclo.objetivo && <p className="text-[15px] whitespace-pre-line">{ciclo.objetivo}</p>}
          <div className="mt-1 flex flex-wrap gap-2">
            <Button variant="outline" className="h-9 rounded-xl" onClick={() => setEditando(true)}>
              {t('ciclos.editar')}
            </Button>
            {admin && (
              <Button variant="ghost" className="h-9 rounded-xl text-destructive" onClick={() => setBorrando(true)}>
                <Trash2 aria-hidden />
                {t('ciclos.borrar')}
              </Button>
            )}
          </div>
          {borrando && (
            <div className="mt-2 flex flex-wrap items-center gap-2 rounded-xl border border-destructive p-3">
              <span className="flex-1 text-sm">{t('ciclos.confirmarBorrar', { nombre: ciclo.nombre })}</span>
              <Button variant="outline" className="h-9 rounded-lg" onClick={() => setBorrando(false)}>
                {t('inscritos.no')}
              </Button>
              <Button variant="destructive" className="h-9 rounded-lg" disabled={ocupado} onClick={() => void borrar()}>
                {t('editorWod.siBorrar')}
              </Button>
            </div>
          )}
        </div>
      )}

      {biblioteca.length > 0 && (
        <UsarDeBiblioteca
          ciclo={ciclo}
          biblioteca={biblioteca}
          alUsar={(fecha) => navegar(rutasAdmin.wodEnFecha(slug, fecha, ciclo.id))}
        />
      )}

      {resultado === 'error' && <Aviso tipo="error">{t('editorWod.error')}</Aviso>}
      {resultado && resultado !== 'error' && (
        <p className="text-sm text-exito">
          {t('ciclos.copiados', { count: resultado.copiados })}
          {resultado.ocupados > 0 && ` ${t('ciclos.yaTenian', { count: resultado.ocupados })}`}
        </p>
      )}

      {semanas.map((lunes, k) => {
        const dias = Array.from({ length: 7 }, (_, d) => sumarDias(lunes, d))
        const tieneDelCiclo = wods.some(
          (w) => w.ciclo_id === ciclo.id && w.fecha && w.fecha >= lunes && w.fecha <= dias[6],
        )
        const actual = hoy >= lunes && hoy <= dias[6]
        return (
          <div key={lunes} className={cn('flex flex-col gap-2 rounded-2xl border bg-card p-4', actual && 'border-primary')}>
            <div className="flex flex-wrap items-center justify-between gap-2">
              <h2 className="titulo text-xl">
                {t('ciclos.semana', { n: k + 1 })}{' '}
                <span className="text-sm font-normal text-muted-foreground">
                  {formatearDia(lunes)} – {formatearDia(dias[6])}
                </span>
              </h2>
              {tieneDelCiclo && k < ciclo.semanas - 1 && (
                <Button variant="outline" className="h-9 rounded-xl" disabled={ocupado} onClick={() => void repetir(k)}>
                  <Repeat aria-hidden />
                  {t('ciclos.repetir')}
                </Button>
              )}
            </div>
            <ul className="flex flex-col divide-y">
              {dias.map((fecha) => {
                const { dia, numero } = partesDia(fecha)
                const delDia = wods.filter((w) => w.fecha === fecha)
                return (
                  <li key={fecha}>
                    <Link
                      to={rutasAdmin.wodEnFecha(slug, fecha, ciclo.id)}
                      className="flex items-center gap-3 py-2 text-sm hover:text-primary"
                    >
                      <span className={cn('w-14 shrink-0 capitalize', fecha === hoy && 'font-bold text-primary')}>
                        {dia} {numero}
                      </span>
                      <span className="flex flex-1 flex-col">
                        {delDia.length === 0 ? (
                          <span className="text-muted-foreground">{t('ciclos.sinWod')}</span>
                        ) : (
                          delDia.map((w) => (
                            <span key={w.id} className={cn('font-semibold', w.ciclo_id !== ciclo.id && 'text-muted-foreground')}>
                              {w.titulo}
                              <span className="font-normal text-muted-foreground">
                                {' · '}
                                {nombreTipo(w.tipo_clase_id)}
                                {w.ciclo_id !== ciclo.id && ` · ${t('ciclos.fueraDelCiclo')}`}
                              </span>
                            </span>
                          ))
                        )}
                      </span>
                      <ChevronRight aria-hidden className="size-4 shrink-0 text-muted-foreground" />
                    </Link>
                  </li>
                )
              })}
            </ul>
          </div>
        )
      })}
    </section>
  )
}

/** Usa un WOD de la biblioteca en un día del ciclo. */
function UsarDeBiblioteca({
  ciclo,
  biblioteca,
  alUsar,
}: {
  ciclo: Ciclo
  biblioteca: WodCorto[]
  alUsar: (fecha: string) => void
}) {
  const { t } = useTranslation()
  const [wodId, setWodId] = useState('')
  const [fecha, setFecha] = useState(ciclo.inicio)
  const [ocupado, setOcupado] = useState(false)
  const [aviso, setAviso] = useState<'repetido' | 'error' | null>(null)

  const usar = async (e: FormEvent) => {
    e.preventDefault()
    setOcupado(true)
    setAviso(null)
    const { error } = await supabase.rpc('copiar_wod', { p_wod_id: wodId, p_fecha: fecha, p_ciclo_id: ciclo.id })
    setOcupado(false)
    if (error) return setAviso(error.code === '23505' ? 'repetido' : 'error')
    alUsar(fecha)
  }

  return (
    <form onSubmit={usar} className="flex flex-col gap-2 rounded-2xl border bg-card p-4">
      <h2 className="text-sm font-semibold">{t('ciclos.usarBiblioteca')}</h2>
      <div className="grid gap-2 sm:grid-cols-[1fr_auto_auto]">
        <select
          required
          aria-label={t('ciclos.elegirWod')}
          value={wodId}
          onChange={(e) => setWodId(e.target.value)}
          className="h-11 rounded-[10px] border bg-background px-3 text-[15px]"
        >
          <option value="" disabled>
            {t('ciclos.elegirWod')}
          </option>
          {biblioteca.map((w) => (
            <option key={w.id} value={w.id}>
              {w.titulo}
            </option>
          ))}
        </select>
        <input
          type="date"
          required
          aria-label={t('biblioteca.queDia')}
          min={ciclo.inicio}
          max={finDe(ciclo)}
          value={fecha}
          onChange={(e) => setFecha(e.target.value)}
          className="h-11 rounded-[10px] border bg-background px-3 text-[15px]"
        />
        <Button type="submit" className="h-11 rounded-xl font-bold" disabled={ocupado || !wodId}>
          {t('biblioteca.copiar')}
        </Button>
      </div>
      {aviso === 'repetido' && <Aviso tipo="error">{t('biblioteca.repetido')}</Aviso>}
      {aviso === 'error' && <Aviso tipo="error">{t('editorWod.error')}</Aviso>}
    </form>
  )
}
