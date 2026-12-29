import { ChevronLeft, ChevronRight, Pencil, Plus, Trash2 } from 'lucide-react'
import { useEffect, useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'

import { AreaTexto, Aviso, Campo } from '@/components/formulario'
import { Button } from '@/components/ui/button'
import { diaDeLaSemana, fechaHoy, formatearDiaSemana, partesDia, sumarDias } from '@/i18n/formato'
import { supabase } from '@/lib/supabase'
import { cn } from '@/lib/utils'
import { useMembresia } from '@/sesion/contexto-membresia'
import { COLUMNAS_WOD, FORMATOS, type Formato, type Wod } from '@/wod/wod'

type Tipo = { id: string; nombre: string; color: string; activo: boolean }

/** Topes de la base (migración 20261229220000_wods). */
const LARGO = { titulo: 120, texto: 4000, escala: 2000 }
const TIME_CAP = { min: 1, max: 180 }

/**
 * /{gym}/admin/wod (F4-02): el coach y el admin escriben el WOD de cada día,
 * también de días futuros. Hay uno para todas las clases y, si hace falta, uno
 * distinto por tipo de clase. Los atletas lo ven desde ese día (F4-03, en la
 * base); el staff los ve todos. Solo el admin borra.
 */
export function EditorWod() {
  const { t } = useTranslation()
  const { gymId, roles } = useMembresia()
  const admin = roles.includes('admin')
  const [hoy] = useState(fechaHoy)
  const [dia, setDia] = useState(hoy)
  const [wods, setWods] = useState<Wod[] | null>(null)
  const [tipos, setTipos] = useState<Tipo[]>([])
  const [error, setError] = useState(false)
  const [recargas, setRecargas] = useState(0)
  /** Qué formulario está abierto: el id de un WOD, 'nuevo' o nada. */
  const [abierto, setAbierto] = useState<string | null>(null)

  const lunes = sumarDias(dia, 1 - diaDeLaSemana(dia))
  const domingo = sumarDias(lunes, 6)

  useEffect(() => {
    let vigente = true
    supabase
      .from('tipos_clase')
      .select('id, nombre, color, activo')
      .eq('gym_id', gymId)
      .order('nombre')
      .then(({ data }) => vigente && setTipos(data ?? []))
    return () => {
      vigente = false
    }
  }, [gymId])

  useEffect(() => {
    let vigente = true
    supabase
      .from('wods')
      .select(COLUMNAS_WOD)
      .eq('gym_id', gymId)
      .gte('fecha', lunes)
      .lte('fecha', domingo)
      .order('fecha')
      .then(({ data, error: e }) => {
        if (!vigente) return
        if (e) setError(true)
        else setWods(data)
      })
    return () => {
      vigente = false
    }
  }, [gymId, lunes, domingo, recargas])

  if (error) return <Aviso tipo="error">{t('editorWod.errorCarga')}</Aviso>

  const delDia = (wods ?? [])
    .filter((w) => w.fecha === dia)
    .sort((a, b) => (a.tipo_clase_id ? 1 : 0) - (b.tipo_clase_id ? 1 : 0))
  const usados = new Set(delDia.map((w) => w.tipo_clase_id))
  const dias = Array.from({ length: 7 }, (_, i) => sumarDias(lunes, i))
  const nombreTipo = (id: string | null) =>
    id ? (tipos.find((x) => x.id === id)?.nombre ?? '—') : t('editorWod.todasLasClases')

  const irA = (fecha: string) => {
    setDia(fecha)
    setAbierto(null)
  }
  const alTerminar = (cambio: boolean) => {
    setAbierto(null)
    if (cambio) setRecargas((n) => n + 1)
  }

  return (
    <section className="mx-auto flex w-full max-w-2xl flex-col gap-4">
      <div className="flex flex-col gap-1">
        <h1 className="titulo text-[34px]">{t('pantallas.editorWod')}</h1>
        <p className="text-sm text-muted-foreground">{t('editorWod.detalle')}</p>
      </div>

      <div className="flex items-center gap-2">
        <Button
          variant="outline"
          className="size-10 shrink-0 rounded-full p-0"
          aria-label={t('editorWod.semanaAnterior')}
          onClick={() => irA(sumarDias(lunes, -7))}
        >
          <ChevronLeft aria-hidden />
        </Button>
        <div className="grid flex-1 grid-cols-7 gap-1" role="group" aria-label={t('reservas.dia')}>
          {dias.map((fecha) => {
            const { dia: nombre, numero } = partesDia(fecha)
            const tiene = (wods ?? []).some((w) => w.fecha === fecha)
            return (
              <button
                key={fecha}
                type="button"
                aria-pressed={dia === fecha}
                aria-label={formatearDiaSemana(fecha)}
                onClick={() => irA(fecha)}
                className={cn(
                  'flex flex-col items-center gap-0.5 rounded-xl border py-2 text-xs',
                  dia === fecha ? 'border-primary bg-primary text-primary-foreground' : 'bg-card',
                  fecha === hoy && dia !== fecha && 'border-primary',
                )}
              >
                <span className="capitalize">{nombre}</span>
                <span className="text-base font-bold">{numero}</span>
                <span
                  aria-hidden
                  className={cn('size-1.5 rounded-full', tiene && (dia === fecha ? 'bg-background' : 'bg-exito'))}
                />
              </button>
            )
          })}
        </div>
        <Button
          variant="outline"
          className="size-10 shrink-0 rounded-full p-0"
          aria-label={t('editorWod.semanaSiguiente')}
          onClick={() => irA(sumarDias(lunes, 7))}
        >
          <ChevronRight aria-hidden />
        </Button>
      </div>
      {dia !== hoy && (
        <button type="button" className="self-center text-sm text-primary underline" onClick={() => irA(hoy)}>
          {t('hoy.volverHoy')}
        </button>
      )}

      <div className="flex flex-col gap-0.5">
        <h2 className="titulo text-2xl capitalize">{formatearDiaSemana(dia)}</h2>
        <p className="text-sm text-muted-foreground">
          {t(dia <= hoy ? 'editorWod.yaLoVen' : 'editorWod.loVeranDesde', { fecha: formatearDiaSemana(dia) })}
        </p>
      </div>

      {!wods ? (
        <div className="h-40" aria-busy="true" />
      ) : (
        <>
          {delDia.length === 0 && abierto !== 'nuevo' && (
            <p className="text-sm text-muted-foreground">{t('editorWod.sinWod')}</p>
          )}
          <ul className="flex flex-col gap-3">
            {delDia.map((w) =>
              abierto === w.id ? (
                <li key={w.id}>
                  <FormularioWod
                    wod={w}
                    fecha={dia}
                    tipos={tipos}
                    usados={usados}
                    admin={admin}
                    alTerminar={alTerminar}
                  />
                </li>
              ) : (
                <li key={w.id} className="flex flex-col gap-2 rounded-2xl border bg-card p-4">
                  <div className="flex items-start gap-3">
                    <div className="flex flex-1 flex-col gap-0.5">
                      <span className="text-xs font-semibold text-muted-foreground uppercase">
                        {nombreTipo(w.tipo_clase_id)} · {t(`wod.formato.${w.formato as Formato}`)}
                        {w.time_cap_min ? ` · ${t('wod.timeCap', { min: w.time_cap_min })}` : ''}
                      </span>
                      <span className="text-lg font-bold">{w.titulo}</span>
                      <span className="line-clamp-3 text-sm whitespace-pre-line">{w.descripcion}</span>
                    </div>
                    <Button variant="outline" className="h-9 rounded-lg" onClick={() => setAbierto(w.id)}>
                      <Pencil aria-hidden />
                      {t('editorWod.editar')}
                    </Button>
                  </div>
                </li>
              ),
            )}
          </ul>

          {abierto === 'nuevo' ? (
            <FormularioWod fecha={dia} tipos={tipos} usados={usados} admin={admin} alTerminar={alTerminar} />
          ) : (
            (!usados.has(null) || tipos.some((x) => x.activo && !usados.has(x.id))) && (
              <Button className="h-11 self-start rounded-xl" onClick={() => setAbierto('nuevo')}>
                <Plus aria-hidden />
                {t(delDia.length === 0 ? 'editorWod.nuevo' : 'editorWod.otroParaTipo')}
              </Button>
            )
          )}
        </>
      )}
    </section>
  )
}

function FormularioWod({
  wod,
  fecha: fechaInicial,
  tipos,
  usados,
  admin,
  alTerminar,
}: {
  wod?: Wod
  fecha: string
  tipos: Tipo[]
  /** Los tipos (o null = todas) que ya tienen WOD ese día. */
  usados: Set<string | null>
  admin: boolean
  alTerminar: (cambio: boolean) => void
}) {
  const { t } = useTranslation()
  const { gymId } = useMembresia()
  // Por defecto, "todas las clases" si está libre; si no, el primer tipo libre.
  const libre = (id: string | null) => !usados.has(id) || id === (wod?.tipo_clase_id ?? undefined)
  const tipoInicial =
    wod?.tipo_clase_id ?? (libre(null) ? '' : (tipos.find((x) => x.activo && libre(x.id))?.id ?? ''))
  const [fecha, setFecha] = useState(wod?.fecha ?? fechaInicial)
  const [tipoId, setTipoId] = useState(tipoInicial)
  const [titulo, setTitulo] = useState(wod?.titulo ?? '')
  const [formato, setFormato] = useState<Formato>((wod?.formato as Formato) ?? 'for_time')
  const [timeCap, setTimeCap] = useState(wod?.time_cap_min ? String(wod.time_cap_min) : '')
  const [calentamiento, setCalentamiento] = useState(wod?.calentamiento ?? '')
  const [fuerza, setFuerza] = useState(wod?.fuerza_skill ?? '')
  const [descripcion, setDescripcion] = useState(wod?.descripcion ?? '')
  const [rx, setRx] = useState(wod?.rx ?? '')
  const [scaled, setScaled] = useState(wod?.scaled ?? '')
  const [notas, setNotas] = useState(wod?.notas ?? '')
  const [ocupado, setOcupado] = useState(false)
  const [borrando, setBorrando] = useState(false)
  const [error, setError] = useState<string | null>(null)

  const guardar = (e: FormEvent) => {
    e.preventDefault()
    setOcupado(true)
    setError(null)
    const datos = {
      fecha,
      tipo_clase_id: tipoId || null,
      titulo: titulo.trim(),
      formato,
      time_cap_min: timeCap ? Number(timeCap) : null,
      calentamiento,
      fuerza_skill: fuerza,
      descripcion,
      rx,
      scaled,
      notas,
    }
    const peticion = wod
      ? supabase.from('wods').update(datos).eq('id', wod.id)
      : supabase.from('wods').insert({ ...datos, gym_id: gymId })
    peticion.then(({ error: err }) => {
      setOcupado(false)
      if (!err) return alTerminar(true)
      setError(t(err.code === '23505' ? 'editorWod.repetido' : 'editorWod.error'))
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
      <h3 className="titulo text-xl">{t(wod ? 'editorWod.editarTitulo' : 'editorWod.nuevoTitulo')}</h3>

      <div className="grid gap-3 sm:grid-cols-2">
        <Campo etiqueta={t('editorWod.fecha')} type="date" required value={fecha} onChange={(e) => setFecha(e.target.value)} />
        <label className="flex flex-col gap-1.5 text-sm font-semibold">
          {t('editorWod.para')}
          <select
            value={tipoId}
            onChange={(e) => setTipoId(e.target.value)}
            className="h-11 rounded-[10px] border bg-background px-3 text-[15px] font-normal"
          >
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
          </select>
        </label>
      </div>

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
      <AreaTexto
        etiqueta={t('wod.fuerzaSkill')}
        maxLength={LARGO.texto}
        placeholder={t('editorWod.fuerzaEjemplo')}
        value={fuerza}
        onChange={(e) => setFuerza(e.target.value)}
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

      <AreaTexto
        etiqueta={t('wod.elWod')}
        required
        rows={5}
        maxLength={LARGO.texto}
        placeholder={t('editorWod.wodEjemplo')}
        value={descripcion}
        onChange={(e) => setDescripcion(e.target.value)}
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
