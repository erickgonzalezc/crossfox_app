import { CalendarDays, ChevronLeft, ChevronRight } from 'lucide-react'
import { useEffect, useRef, useState } from 'react'
import { useTranslation } from 'react-i18next'

import { Aviso } from '@/components/formulario'
import { Button } from '@/components/ui/button'
import { fechaHoy, formatearDiaSemana, sumarDias } from '@/i18n/formato'
import { supabase } from '@/lib/supabase'
import { useMembresia } from '@/sesion/contexto-membresia'
import { VistaWod } from '@/wod/vista-wod'
import { COLUMNAS_WOD, type Wod } from '@/wod/wod'

/** Hasta dónde se puede ir hacia atrás. */
const DIAS_ATRAS = 60

type Datos = { wods: Wod[]; tipos: Map<string, string>; misTipos: Set<string> }

/**
 * /{gym}/wod (F4-04): el WOD del día para el atleta, pensado para el celular.
 * Muestra el de todas las clases y los de cada tipo; si el atleta reservó una
 * clase ese día, el de su tipo va primero. Se puede ir a días anteriores, nunca
 * a los futuros: la base no los entrega (F4-03), y aquí ni se ofrecen.
 */
export function WodDelDia() {
  const { t } = useTranslation()
  const { gymId, id: miembroId } = useMembresia()
  const [hoy] = useState(fechaHoy)
  const [dia, setDia] = useState(hoy)
  const [datos, setDatos] = useState<Datos | null>(null)
  const [error, setError] = useState(false)
  const selector = useRef<HTMLInputElement>(null)

  useEffect(() => {
    let vigente = true
    Promise.all([
      supabase.from('wods').select(COLUMNAS_WOD).eq('gym_id', gymId).eq('fecha', dia),
      supabase.from('tipos_clase').select('id, nombre').eq('gym_id', gymId),
      supabase.from('reservas').select('sesion_id').eq('miembro_id', miembroId).eq('fecha_local', dia).neq('estado', 'cancelada'),
      supabase.from('sesiones').select('id, tipo_clase_id').eq('gym_id', gymId).eq('fecha_local', dia),
    ]).then(([w, tc, r, s]) => {
      if (!vigente) return
      if (w.error || tc.error) return setError(true)
      const mias = new Set((r.data ?? []).map((x) => x.sesion_id))
      setDatos({
        wods: w.data,
        tipos: new Map(tc.data.map((x) => [x.id, x.nombre])),
        misTipos: new Set((s.data ?? []).filter((x) => mias.has(x.id)).map((x) => x.tipo_clase_id)),
      })
    })
    return () => {
      vigente = false
    }
  }, [gymId, miembroId, dia])

  if (error) return <Aviso tipo="error">{t('wod.errorCarga')}</Aviso>

  // Primero el de la clase que reservé, luego el de todas, luego los demás tipos.
  const orden = (w: Wod) => (w.tipo_clase_id && datos?.misTipos.has(w.tipo_clase_id) ? 0 : w.tipo_clase_id ? 2 : 1)
  const wods = [...(datos?.wods ?? [])].sort((a, b) => orden(a) - orden(b))
  const paraQuien = (w: Wod) =>
    w.tipo_clase_id ? (datos?.tipos.get(w.tipo_clase_id) ?? '—') : t('editorWod.todasLasClases')
  const minimo = sumarDias(hoy, -DIAS_ATRAS)
  const irA = (fecha: string) => {
    // Solo días permitidos: de hace 60 días a hoy.
    if (!fecha || fecha < minimo || fecha > hoy || fecha === dia) return
    setDia(fecha)
    setDatos(null)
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

      {!datos ? (
        <div className="h-96" aria-busy="true" />
      ) : wods.length === 0 ? (
        <p className="rounded-2xl border bg-card p-5 text-sm text-muted-foreground">
          {t(dia === hoy ? 'wod.sinWodHoy' : 'wod.sinWod')}
        </p>
      ) : (
        wods.map((w) => (
          <VistaWod key={w.id} wod={w} paraQuien={paraQuien(w)} className="rounded-2xl border bg-card p-4" />
        ))
      )}
    </section>
  )
}
