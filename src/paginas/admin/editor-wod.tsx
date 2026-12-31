import { BookmarkPlus, ChevronLeft, ChevronRight, Copy, Pencil, Plus } from 'lucide-react'
import { useEffect, useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Link, useSearchParams } from 'react-router'

import { Aviso } from '@/components/formulario'
import { Pestanas } from '@/components/pestanas'
import { Button } from '@/components/ui/button'
import { diaDeLaSemana, fechaHoy, formatearDiaSemana, partesDia, sumarDias } from '@/i18n/formato'
import { supabase } from '@/lib/supabase'
import { cn } from '@/lib/utils'
import { useGym } from '@/rutas/contexto-gym'
import { rutasAdmin } from '@/rutas/rutas'
import { useMembresia } from '@/sesion/contexto-membresia'
import { useUnidadBox } from '@/wod/unidad-box'
import { VistaWod } from '@/wod/vista-wod'
import { COLUMNAS_WOD, type Wod } from '@/wod/wod'

import { FormularioWod, type AtletaPrograma, type CicloRango, type Tipo } from './formulario-wod'

const FECHA = /^\d{4}-\d{2}-\d{2}$/

/** F4-10: el WOD con el nombre de su atleta, si es personal. */
type WodEditor = Wod & { atleta: { nombre: string; apellidos: string } | null }
/** F4-10: un atleta con programa personal ese día. */
type ConPrograma = { miembro_id: string; nombre: string; apellidos: string; plan_nombre: string }

const nombreCompleto = (m: { nombre: string; apellidos: string }) => [m.nombre, m.apellidos].filter(Boolean).join(' ')

/**
 * /{gym}/admin/wod (F4-02): el coach y el admin escriben el WOD de cada día,
 * también de días futuros. Hay uno para todas las clases y, si hace falta, uno
 * distinto por tipo de clase. Los atletas lo ven desde ese día (F4-03, en la
 * base); el staff los ve todos. Solo el admin borra.
 *
 * F4-07: con ?date= abre ese día y con ?cycle= los WOD nuevos de las fechas
 * del ciclo quedan en él (así llega desde la pantalla del ciclo).
 *
 * F4-10: debajo, el programa personal de cada atleta cuyo plan lo incluye ese
 * día. Solo lo ve ese atleta.
 */
export function EditorWod() {
  const { t } = useTranslation()
  const { gymId, roles } = useMembresia()
  const { slug } = useGym()
  const admin = roles.includes('admin')
  const [parametros] = useSearchParams()
  const [hoy] = useState(fechaHoy)
  const [dia, setDia] = useState(() => {
    const f = parametros.get('date')
    return f && FECHA.test(f) ? f : hoy
  })
  const cicloId = parametros.get('cycle')
  const [ciclo, setCiclo] = useState<CicloRango | null>(null)
  const [aviso, setAviso] = useState<'biblioteca' | 'error' | null>(null)
  const [wods, setWods] = useState<WodEditor[] | null>(null)
  const [conPrograma, setConPrograma] = useState<ConPrograma[]>([])
  /** F4-10: la pestaña (WOD de las clases o programas personales) y el atleta abierto; null = la lista. */
  const [pestana, setPestana] = useState<'clases' | 'programas'>('clases')
  const [elegido, setElegido] = useState<string | null>(null)
  const [tipos, setTipos] = useState<Tipo[]>([])
  const [error, setError] = useState(false)
  const [recargas, setRecargas] = useState(0)
  /** Qué formulario está abierto: el id de un WOD, 'nuevo', una copia o nada. */
  const [abierto, setAbierto] = useState<string | null>(null)
  /** F4-05: el WOD que se está duplicando. */
  const [copia, setCopia] = useState<WodEditor | null>(null)
  const unidadBox = useUnidadBox(gymId)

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
    if (!cicloId) return
    let vigente = true
    supabase
      .from('ciclos_programacion')
      .select('id, nombre, inicio, semanas')
      .eq('id', cicloId)
      .maybeSingle()
      .then(({ data }) => {
        if (vigente && data)
          setCiclo({ id: data.id, nombre: data.nombre, inicio: data.inicio, fin: sumarDias(data.inicio, data.semanas * 7 - 1) })
      })
    return () => {
      vigente = false
    }
  }, [cicloId])

  useEffect(() => {
    let vigente = true
    supabase
      .from('wods')
      .select(`${COLUMNAS_WOD}, atleta:miembros!wods_gym_id_miembro_id_fkey(nombre, apellidos)`)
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

  // F4-10: quién tiene programa personal ese día.
  useEffect(() => {
    let vigente = true
    supabase
      .rpc('atletas_con_programa', { p_gym_id: gymId, p_fecha: dia })
      .then(({ data }) => vigente && setConPrograma((data ?? []).sort((a, b) => nombreCompleto(a).localeCompare(nombreCompleto(b)))))
    return () => {
      vigente = false
    }
  }, [gymId, dia, recargas])

  if (error) return <Aviso tipo="error">{t('editorWod.errorCarga')}</Aviso>

  const delDia = (wods ?? [])
    .filter((w) => w.fecha === dia && !w.miembro_id)
    .sort((a, b) => (a.tipo_clase_id ? 1 : 0) - (b.tipo_clase_id ? 1 : 0))
  const usados = new Set(delDia.map((w) => w.tipo_clase_id))
  const dias = Array.from({ length: 7 }, (_, i) => sumarDias(lunes, i))
  // F4-10: los atletas con programa ese día y los que ya tienen WOD personal
  // (aunque su plan haya vencido), cada uno con su WOD si ya lo tiene.
  const personales = (wods ?? []).filter((w) => w.fecha === dia && w.miembro_id)
  const programas = [
    ...conPrograma.map((a) => ({
      atleta: { id: a.miembro_id, nombre: nombreCompleto(a) },
      plan: a.plan_nombre as string | null,
      wod: personales.find((w) => w.miembro_id === a.miembro_id),
    })),
    ...personales
      .filter((w) => !conPrograma.some((a) => a.miembro_id === w.miembro_id))
      .map((w) => ({
        atleta: { id: w.miembro_id as string, nombre: w.atleta ? nombreCompleto(w.atleta) : '—' },
        plan: null,
        wod: w as WodEditor | undefined,
      })),
  ]
  // Sin programas ese día no hay pestañas: solo el WOD de las clases.
  const vista = programas.length > 0 ? pestana : 'clases'
  // Un programa a la vez. Si el atleta abierto no tiene programa ese día, se ve la lista.
  const visto = programas.find((p) => p.atleta.id === elegido)
  const listos = programas.filter((p) => p.wod).length
  // F4-10: los atletas que se pueden elegir en "Para" de un WOD nuevo.
  const atletasLibres = programas.filter((p) => !p.wod && p.plan).map((p) => p.atleta)
  const claseLibre = !usados.has(null) || tipos.some((x) => x.activo && !usados.has(x.id))
  /** Abre el programa de un atleta; si todavía no lo tiene, de una vez el formulario. */
  const abrirPrograma = (id: string, tieneWod: boolean) => {
    setElegido(id)
    setAbierto(tieneWod ? null : `programa:${id}`)
  }
  const volverALista = () => {
    setElegido(null)
    setAbierto(null)
    setCopia(null)
  }
  const atletaDe = (w: WodEditor): AtletaPrograma | null =>
    w.miembro_id ? { id: w.miembro_id, nombre: w.atleta ? nombreCompleto(w.atleta) : '—' } : null
  const nombreTipo = (id: string | null) =>
    id ? (tipos.find((x) => x.id === id)?.nombre ?? '—') : t('editorWod.todasLasClases')

  const irA = (fecha: string) => {
    setAviso(null)
    setDia(fecha)
    setAbierto(null)
    setCopia(null)
  }
  /** Al guardar se va a la fecha del WOD, por si se guardó en otro día. */
  const alTerminar = (cambio: boolean, fecha?: string) => {
    setAbierto(null)
    setCopia(null)
    if (fecha && fecha !== dia) setDia(fecha)
    if (cambio) setRecargas((n) => n + 1)
  }
  /** F4-07: una copia en la biblioteca, para usarla otra vez. */
  const aBiblioteca = async (w: Wod) => {
    setAviso(null)
    // p_fecha nula = a la biblioteca. Los tipos generados no marcan los
    // parámetros de una función como opcionales, pero la función acepta null.
    const { error: err } = await supabase.rpc('copiar_wod', { p_wod_id: w.id, p_fecha: null as unknown as string })
    setAviso(err ? 'error' : 'biblioteca')
  }
  const duplicar = (w: WodEditor) => {
    setCopia(w)
    setAbierto('copia')
  }

  return (
    <section className="mx-auto flex w-full max-w-2xl flex-col gap-4">
      <div className="flex flex-col gap-1">
        <h1 className="titulo text-[34px]">{t('pantallas.editorWod')}</h1>
        <p className="text-sm text-muted-foreground">{t('editorWod.detalle')}</p>
        <nav className="flex flex-wrap gap-x-4 gap-y-1 text-sm font-semibold">
          <Link to={rutasAdmin.ciclos(slug)} className="text-primary hover:underline">
            {t('editorWod.verCiclos')}
          </Link>
          <Link to={rutasAdmin.biblioteca(slug)} className="text-primary hover:underline">
            {t('editorWod.verBiblioteca')}
          </Link>
          <Link to={rutasAdmin.movimientos(slug)} className="text-primary hover:underline">
            {t('editorWod.verCatalogo')}
          </Link>
        </nav>
      </div>

      {ciclo && (
        <div className="flex flex-wrap items-center justify-between gap-2 rounded-xl border border-primary/40 bg-primary/5 p-3 text-sm">
          <span>{t('editorWod.programandoCiclo', { nombre: ciclo.nombre })}</span>
          <Link to={rutasAdmin.ciclo(slug, ciclo.id)} className="font-semibold text-primary hover:underline">
            {t('editorWod.volverCiclo')}
          </Link>
        </div>
      )}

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
        <h2 className="titulo text-2xl first-letter:uppercase">{formatearDiaSemana(dia)}</h2>
        <p className="text-sm text-muted-foreground">
          {t(dia <= hoy ? 'editorWod.yaLoVen' : 'editorWod.loVeranDesde', { fecha: formatearDiaSemana(dia) })}
        </p>
      </div>

      {!wods ? (
        <div className="h-40" aria-busy="true" />
      ) : (
        <>
          {programas.length > 0 && (
            <Pestanas
              etiqueta={t('programa.queEditar')}
              valor={vista}
              alCambiar={(p) => {
                setPestana(p)
                setAbierto(null)
                setCopia(null)
              }}
              opciones={[
                { valor: 'clases', texto: t('programa.tabClases') },
                { valor: 'programas', texto: t('programa.tabProgramas'), cuenta: programas.length },
              ]}
            />
          )}
          {aviso === 'biblioteca' && <p className="text-sm text-exito">{t('editorWod.enBiblioteca')}</p>}
          {aviso === 'error' && <Aviso tipo="error">{t('editorWod.error')}</Aviso>}

          {vista === 'clases' ? (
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
                        unidadBox={unidadBox}
                        ciclo={ciclo}
                        alTerminar={alTerminar}
                      />
                    </li>
                  ) : (
                    <li key={w.id} className="rounded-2xl border bg-card p-4">
                      <VistaWod
                        wod={w}
                        paraQuien={nombreTipo(w.tipo_clase_id)}
                        acciones={
                          <>
                            <Button variant="outline" className="h-9 rounded-lg" onClick={() => setAbierto(w.id)}>
                              <Pencil aria-hidden />
                              {t('editorWod.editar')}
                            </Button>
                            <Button variant="outline" className="h-9 rounded-lg" onClick={() => duplicar(w)}>
                              <Copy aria-hidden />
                              {t('editorWod.duplicar')}
                            </Button>
                            <Button variant="ghost" className="h-9 rounded-lg" onClick={() => void aBiblioteca(w)}>
                              <BookmarkPlus aria-hidden />
                              {t('editorWod.aBiblioteca')}
                            </Button>
                          </>
                        }
                      />
                    </li>
                  ),
                )}
              </ul>

              {abierto === 'copia' && copia ? (
                <FormularioWod
                  key={`copia-${copia.id}`}
                  base={copia}
                  fecha={sumarDias(dia > hoy ? dia : hoy, 1)}
                  tipos={tipos}
                  usados={new Set()}
                  admin={admin}
                  unidadBox={unidadBox}
                  ciclo={ciclo}
                  alTerminar={alTerminar}
                />
              ) : abierto === 'nuevo' ? (
                <FormularioWod
                  fecha={dia}
                  tipos={tipos}
                  usados={usados}
                  admin={admin}
                  unidadBox={unidadBox}
                  ciclo={ciclo}
                  // Si las clases ya tienen su WOD, arranca con el primer atleta que falta.
                  atleta={claseLibre ? null : (atletasLibres[0] ?? null)}
                  atletasLibres={atletasLibres}
                  alTerminar={alTerminar}
                />
              ) : (
                (claseLibre || atletasLibres.length > 0) && (
                  <Button className="h-11 self-start rounded-xl" onClick={() => setAbierto('nuevo')}>
                    <Plus aria-hidden />
                    {t(delDia.length === 0 ? 'editorWod.nuevo' : 'programa.nuevoWod')}
                  </Button>
                )
              )}
            </>
          ) : !visto ? (
            // F4-10: una fila por atleta; al tocarla se abre solo su programa.
            <>
              {abierto === 'nuevo-programa' && atletasLibres.length > 0 ? (
                <FormularioWod
                  fecha={dia}
                  tipos={tipos}
                  usados={usados}
                  admin={admin}
                  unidadBox={unidadBox}
                  atleta={atletasLibres[0]}
                  atletasLibres={atletasLibres}
                  alTerminar={alTerminar}
                />
              ) : (
                atletasLibres.length > 0 && (
                  <Button className="h-11 self-start rounded-xl" onClick={() => setAbierto('nuevo-programa')}>
                    <Plus aria-hidden />
                    {t('programa.nuevo')}
                  </Button>
                )
              )}
              <p className="text-sm text-muted-foreground">{t('programa.listos', { listos, total: programas.length })}</p>
              <ul className="flex flex-col divide-y overflow-hidden rounded-2xl border bg-card">
                {programas.map(({ atleta, wod: w }) => (
                  <li key={atleta.id}>
                    <button
                      type="button"
                      onClick={() => abrirPrograma(atleta.id, !!w)}
                      className="flex w-full items-center gap-3 px-4 py-3 text-left hover:bg-muted/50"
                    >
                      <span
                        aria-hidden
                        className={cn(
                          'size-2.5 shrink-0 rounded-full',
                          w ? 'bg-exito' : 'border-2 border-muted-foreground',
                        )}
                      />
                      <span className="flex min-w-0 flex-1 flex-col">
                        <span className="truncate font-semibold">{atleta.nombre}</span>
                        <span className={cn('truncate text-sm', w ? 'text-muted-foreground' : 'text-primary')}>
                          {w ? w.titulo : `+ ${t('programa.escribir')}`}
                        </span>
                      </span>
                      <span
                        className={cn(
                          'shrink-0 rounded-full border px-2 py-0.5 text-xs font-semibold',
                          w ? 'border-exito text-exito' : 'text-muted-foreground',
                        )}
                      >
                        {t(w ? 'programa.listo' : 'programa.falta')}
                      </span>
                      <ChevronRight aria-hidden className="size-4 shrink-0 text-muted-foreground" />
                    </button>
                  </li>
                ))}
              </ul>
            </>
          ) : (
            <div className="flex flex-col gap-3">
              <button
                type="button"
                onClick={volverALista}
                className="flex items-center gap-1 self-start text-sm font-semibold text-muted-foreground hover:text-foreground"
              >
                <ChevronLeft aria-hidden className="size-4" />
                {t('programa.todos')}
              </button>
              <div className="flex flex-wrap items-baseline justify-between gap-x-3">
                <h3 className="titulo text-xl">{visto.atleta.nombre}</h3>
                <span className="text-xs text-muted-foreground">{visto.plan ?? t('programa.sinPlan')}</span>
              </div>
              {abierto === 'copia' && copia ? (
                <FormularioWod
                  key={`copia-${copia.id}`}
                  base={copia}
                  fecha={sumarDias(dia > hoy ? dia : hoy, 1)}
                  tipos={tipos}
                  usados={new Set()}
                  admin={admin}
                  unidadBox={unidadBox}
                  atleta={atletaDe(copia)}
                  alTerminar={alTerminar}
                />
              ) : visto.wod && abierto === visto.wod.id ? (
                <FormularioWod
                  wod={visto.wod}
                  fecha={dia}
                  tipos={tipos}
                  usados={new Set()}
                  admin={admin}
                  unidadBox={unidadBox}
                  atleta={visto.atleta}
                  alTerminar={alTerminar}
                />
              ) : !visto.wod && abierto === `programa:${visto.atleta.id}` ? (
                <FormularioWod
                  fecha={dia}
                  tipos={tipos}
                  usados={usados}
                  admin={admin}
                  unidadBox={unidadBox}
                  atleta={visto.atleta}
                  atletasLibres={atletasLibres}
                  alTerminar={alTerminar}
                />
              ) : visto.wod ? (
                <div className="rounded-2xl border bg-card p-4">
                  <VistaWod
                    wod={visto.wod}
                    paraQuien={t('programa.de', { nombre: visto.atleta.nombre })}
                    acciones={
                      <>
                        <Button variant="outline" className="h-9 rounded-lg" onClick={() => setAbierto(visto.wod!.id)}>
                          <Pencil aria-hidden />
                          {t('editorWod.editar')}
                        </Button>
                        <Button variant="outline" className="h-9 rounded-lg" onClick={() => duplicar(visto.wod!)}>
                          <Copy aria-hidden />
                          {t('editorWod.duplicar')}
                        </Button>
                      </>
                    }
                  />
                </div>
              ) : (
                <div className="flex flex-col gap-3 rounded-2xl border border-dashed p-4">
                  <p className="text-sm text-muted-foreground">{t('programa.sinWod')}</p>
                  <Button
                    className="h-10 self-start rounded-xl"
                    onClick={() => setAbierto(`programa:${visto.atleta.id}`)}
                  >
                    <Plus aria-hidden />
                    {t('programa.escribir')}
                  </Button>
                </div>
              )}
            </div>
          )}
        </>
      )}
    </section>
  )
}
