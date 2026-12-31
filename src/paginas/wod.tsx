import { CalendarDays, ChevronLeft, ChevronRight, History, Medal, WifiOff } from 'lucide-react'
import { useEffect, useRef, useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'

import { Aviso } from '@/components/formulario'
import { Button } from '@/components/ui/button'
import { fechaHoy, formatearDiaSemana, sumarDias } from '@/i18n/formato'
import { useGym } from '@/rutas/contexto-gym'
import { rutasAtleta } from '@/rutas/rutas'
import { useMembresia } from '@/sesion/contexto-membresia'
import { ListaWods } from '@/wod/lista-wods'
import { esFallaDeRed, guardarWod, leerWod, type WodGuardado } from '@/wod/sin-senal'
import { AvisoCopia } from '@/wod/wod-sin-senal'
import { cargarWodDelDia } from '@/wod/wod-del-dia'

/** Hasta dónde se puede ir hacia atrás. */
const DIAS_ATRAS = 60

/** Lo que se muestra: lo que llegó de la base o, sin señal, la copia guardada (F4-08). */
type Datos = WodGuardado & { guardado: boolean }

/**
 * /{gym}/wod (F4-04): el WOD del día para el atleta, pensado para el celular.
 * Muestra el de todas las clases y los de cada tipo; si el atleta reservó una
 * clase ese día, el de su tipo va primero. Se puede ir a días anteriores, nunca
 * a los futuros: la base no los entrega (F4-03), y aquí ni se ofrecen.
 *
 * F4-08: el WOD de hoy se guarda en el celular cada vez que carga; sin señal
 * se muestra esa copia.
 *
 * F7-01: bajo cada WOD, el atleta anota su resultado; F7-03: el enlace a su
 * historial.
 */
export function WodDelDia() {
  const { t } = useTranslation()
  const { gymId, id: miembroId } = useMembresia()
  const { slug } = useGym()
  const [hoy] = useState(fechaHoy)
  const [dia, setDia] = useState(hoy)
  const [datos, setDatos] = useState<Datos | null>(null)
  const [error, setError] = useState<'red' | 'otro' | null>(null)
  const selector = useRef<HTMLInputElement>(null)

  useEffect(() => {
    let vigente = true
    cargarWodDelDia(gymId, miembroId, dia)
      .then((d) => {
        if (!vigente) return
        setError(null)
        setDatos({ ...d, guardado: false })
        if (dia === hoy) guardarWod(slug, d)
      })
      .catch((e: { message?: string }) => {
        if (!vigente) return
        const copia = leerWod(slug)
        if (esFallaDeRed(e) && copia?.fecha === dia) return setDatos({ ...copia, guardado: true })
        setError(esFallaDeRed(e) ? 'red' : 'otro')
      })
    return () => {
      vigente = false
    }
  }, [gymId, miembroId, slug, dia, hoy])

  const copia = error === 'red' ? leerWod(slug) : null
  const minimo = sumarDias(hoy, -DIAS_ATRAS)
  const irA = (fecha: string) => {
    // Solo días permitidos: de hace 60 días a hoy.
    if (!fecha || fecha < minimo || fecha > hoy || fecha === dia) return
    setDia(fecha)
    setDatos(null)
    setError(null)
  }
  const abrirCalendario = () => {
    const entrada = selector.current
    if (!entrada) return
    // showPicker abre el calendario del celular; si el navegador no lo tiene,
    // basta con enfocar la fecha.
    if (typeof entrada.showPicker === 'function') entrada.showPicker()
    else entrada.focus()
  }

  return (
    <section className="mx-auto flex w-full max-w-md flex-col gap-4">
      <div className="flex items-center justify-between gap-2">
        <Button
          variant="outline"
          className="size-10 rounded-full p-0"
          aria-label={t('hoy.anterior')}
          disabled={dia <= minimo}
          onClick={() => irA(sumarDias(dia, -1))}
        >
          <ChevronLeft aria-hidden />
        </Button>
        <div className="flex flex-col items-center">
          <h1 className="titulo text-[30px]">{t(dia === hoy ? 'wod.deHoy' : 'wod.deOtroDia')}</h1>
          <span className="text-sm text-muted-foreground first-letter:uppercase">{formatearDiaSemana(dia)}</span>
        </div>
        {/* Nunca hacia el futuro: el WOD de mañana es sorpresa. */}
        <Button
          variant="outline"
          className="size-10 rounded-full p-0"
          aria-label={t('hoy.siguiente')}
          disabled={dia >= hoy}
          onClick={() => irA(sumarDias(dia, 1))}
        >
          <ChevronRight aria-hidden />
        </Button>
        <div className="relative">
          <Button
            variant="outline"
            className="size-10 rounded-full p-0"
            aria-label={t('wod.elegirFecha')}
            title={t('wod.elegirFecha')}
            onClick={abrirCalendario}
          >
            <CalendarDays aria-hidden />
          </Button>
          {/* El selector nativo, invisible bajo el botón: en el celular abre su calendario. */}
          <input
            ref={selector}
            type="date"
            tabIndex={-1}
            aria-hidden
            min={minimo}
            max={hoy}
            value={dia}
            onChange={(e) => irA(e.target.value)}
            className="pointer-events-none absolute inset-0 opacity-0"
          />
        </div>
      </div>
      {dia !== hoy && (
        <button type="button" className="self-center text-sm text-primary underline" onClick={() => irA(hoy)}>
          {t('hoy.volverHoy')}
        </button>
      )}

      {error === 'otro' && <Aviso tipo="error">{t('wod.errorCarga')}</Aviso>}
      {error === 'red' && (
        <div className="flex flex-col items-start gap-2 rounded-2xl border p-4 text-sm">
          <p className="flex items-center gap-2 font-semibold">
            <WifiOff aria-hidden className="size-4" />
            {t('wod.sinSenalTitulo')}
          </p>
          <p className="text-muted-foreground">{t(copia ? 'wod.sinSenalOtroDia' : 'wod.sinSenalNada')}</p>
          {copia && copia.fecha >= minimo && (
            <Button variant="outline" className="h-10 rounded-xl" onClick={() => irA(copia.fecha)}>
              {t('wod.verGuardado', { fecha: formatearDiaSemana(copia.fecha) })}
            </Button>
          )}
        </div>
      )}

      <div className="flex items-center justify-center gap-5">
        <Link to={rutasAtleta.resultados(slug)} className="flex items-center gap-1.5 text-sm font-semibold text-primary">
          <History aria-hidden className="size-4" />
          {t('resultado.verHistorial')}
        </Link>
        {/* F7-04: los récords personales y la calculadora de porcentajes (F7-09). */}
        <Link to={rutasAtleta.records(slug)} className="flex items-center gap-1.5 text-sm font-semibold text-primary">
          <Medal aria-hidden className="size-4" />
          {t('records.titulo')}
        </Link>
      </div>

      {datos?.guardado && <AvisoCopia guardadoEn={datos.guardadoEn} />}
      {!datos ? (
        !error && <div className="h-96" aria-busy="true" />
      ) : datos.wods.length === 0 ? (
        <p className="rounded-2xl border bg-card p-5 text-sm text-muted-foreground">
          {t(dia === hoy ? 'wod.sinWodHoy' : 'wod.sinWod')}
        </p>
      ) : (
        <ListaWods datos={datos} conResultado={!datos.guardado} />
      )}
    </section>
  )
}
