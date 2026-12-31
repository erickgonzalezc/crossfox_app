import { CalendarDays, ChevronLeft, ChevronRight, RefreshCw, Trophy } from 'lucide-react'
import { useEffect, useRef, useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Link, useSearchParams } from 'react-router'

import { Aviso } from '@/components/formulario'
import { Button } from '@/components/ui/button'
import { fechaHoy, formatearDiaSemana, sumarDias } from '@/i18n/formato'
import { supabase } from '@/lib/supabase'
import { useGym } from '@/rutas/contexto-gym'
import { rutasAdmin } from '@/rutas/rutas'
import { useMembresia } from '@/sesion/contexto-membresia'
import { COLUMNAS_RESULTADO, compararResultados, textoResultado, type Resultado } from '@/wod/resultado'
import type { Formato } from '@/wod/wod'

type WodDia = { id: string; titulo: string; formato: string; unidad_peso: string; tipo_clase_id: string | null }
type Fila = Resultado & { miembros: { nombre: string; apellidos: string | null } | null }
type Datos = { wods: WodDia[]; tipos: Map<string, string>; resultados: Fila[] }

const esFecha = (s: string | null): s is string => !!s && /^\d{4}-\d{2}-\d{2}$/.test(s)

/**
 * /{gym}/admin/classes/results?date= (F7-12, en lugar del bloque de F7-05 en
 * la lista de inscritos): el staff elige un día y ve, por cada WOD de ese
 * día, los resultados de todos los atletas, ordenados como en la pizarra (Rx
 * primero). La base ya le deja leer los resultados de su gym (F7-02).
 */
export function ResultadosDelDia() {
  const { t } = useTranslation()
  const { gymId } = useMembresia()
  const { slug } = useGym()
  const [parametros, setParametros] = useSearchParams()
  const [hoy] = useState(fechaHoy)
  const pedido = parametros.get('date')
  const dia = esFecha(pedido) && pedido <= hoy ? pedido : hoy
  const [datos, setDatos] = useState<(Datos & { dia: string }) | null>(null)
  const [error, setError] = useState(false)
  const [recargas, setRecargas] = useState(0)
  const selector = useRef<HTMLInputElement>(null)

  useEffect(() => {
    let vigente = true
    Promise.all([
      supabase
        .from('wods')
        .select('id, titulo, formato, unidad_peso, tipo_clase_id')
        .eq('gym_id', gymId)
        .eq('fecha', dia),
      supabase.from('tipos_clase').select('id, nombre').eq('gym_id', gymId),
    ]).then(async ([w, tc]) => {
      if (!vigente) return
      if (w.error || tc.error) return setError(true)
      const wods = w.data ?? []
      const r = wods.length
        ? await supabase
            .from('resultados')
            .select(`${COLUMNAS_RESULTADO}, miembros(nombre, apellidos)`)
            .in(
              'wod_id',
              wods.map((x) => x.id),
            )
        : { data: [], error: null }
      if (!vigente) return
      if (r.error) return setError(true)
      setError(false)
      // El WOD de todas las clases primero; luego los de cada tipo.
      wods.sort((a, b) => Number(!!a.tipo_clase_id) - Number(!!b.tipo_clase_id))
      setDatos({ dia, wods, tipos: new Map((tc.data ?? []).map((x) => [x.id, x.nombre])), resultados: r.data ?? [] })
    })
    return () => {
      vigente = false
    }
  }, [gymId, dia, recargas])

  const irA = (fecha: string) => {
    if (!esFecha(fecha) || fecha > hoy || fecha === dia) return
    setParametros(fecha === hoy ? {} : { date: fecha }, { replace: true })
  }
  const abrirCalendario = () => {
    const entrada = selector.current
    if (!entrada) return
    if (typeof entrada.showPicker === 'function') entrada.showPicker()
    else entrada.focus()
  }
  const listos = datos?.dia === dia ? datos : null

  return (
    <div className="flex max-w-3xl flex-col gap-5">
      <Link
        to={rutasAdmin.clases(slug)}
        className="-mb-2 flex items-center gap-1 self-start text-sm font-semibold text-muted-foreground hover:text-foreground"
      >
        <ChevronLeft className="size-4" aria-hidden />
        {t('pantallas.clases')}
      </Link>
      <h1 className="titulo text-[34px]">{t('resultadosDia.titulo')}</h1>

      <div className="flex items-center gap-2">
        <Button
          variant="outline"
          className="size-10 rounded-full p-0"
          aria-label={t('hoy.anterior')}
          onClick={() => irA(sumarDias(dia, -1))}
        >
          <ChevronLeft aria-hidden />
        </Button>
        <span className="flex-1 text-center font-semibold first-letter:uppercase">{formatearDiaSemana(dia)}</span>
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
          <input
            ref={selector}
            type="date"
            tabIndex={-1}
            aria-hidden
            max={hoy}
            value={dia}
            onChange={(e) => irA(e.target.value)}
            className="pointer-events-none absolute inset-0 opacity-0"
          />
        </div>
        <Button
          variant="ghost"
          className="size-10 rounded-full p-0"
          aria-label={t('resultadosDia.actualizar')}
          title={t('resultadosDia.actualizar')}
          onClick={() => setRecargas((n) => n + 1)}
        >
          <RefreshCw aria-hidden />
        </Button>
      </div>
      {dia !== hoy && (
        <button type="button" className="self-center text-sm text-primary underline" onClick={() => irA(hoy)}>
          {t('hoy.volverHoy')}
        </button>
      )}

      {error && <Aviso tipo="error">{t('resultadosDia.errorCarga')}</Aviso>}
      {!listos ? (
        !error && <div className="h-48" aria-busy="true" />
      ) : listos.wods.length === 0 ? (
        <p className="rounded-2xl border bg-card p-5 text-sm text-muted-foreground">{t('resultadosDia.sinWod')}</p>
      ) : (
        listos.wods.map((w) => (
          <TarjetaWod
            key={w.id}
            wod={w}
            paraQuien={w.tipo_clase_id ? (listos.tipos.get(w.tipo_clase_id) ?? '—') : t('editorWod.todasLasClases')}
            resultados={listos.resultados.filter((r) => r.wod_id === w.id)}
          />
        ))
      )}
    </div>
  )
}

function TarjetaWod({ wod, paraQuien, resultados }: { wod: WodDia; paraQuien: string; resultados: Fila[] }) {
  const { t } = useTranslation()
  const orden = [...resultados].sort(compararResultados(wod.formato))

  return (
    <section className="flex flex-col gap-3 rounded-2xl border bg-card p-4">
      <header className="flex flex-col gap-1">
        <span className="text-xs font-semibold tracking-wide text-muted-foreground uppercase">
          {paraQuien} · {t(`wod.formato.${wod.formato as Formato}`)}
        </span>
        <h2 className="titulo flex items-center gap-2 text-2xl">
          <Trophy aria-hidden className="size-5 text-primary" />
          {wod.titulo}
        </h2>
        <span className="text-sm text-muted-foreground">{t('resultadosDia.anotaron', { count: orden.length })}</span>
      </header>
      {orden.length > 0 && (
        <ol className="flex flex-col">
          {orden.map((r, i) => (
            <li key={r.id} className="flex flex-col border-b py-2 last:border-b-0">
              <div className="flex items-baseline gap-2 text-sm">
                <span className="w-6 text-right text-xs text-muted-foreground">{i + 1}.</span>
                <span className="flex-1 font-semibold">
                  {r.miembros ? [r.miembros.nombre, r.miembros.apellidos].filter(Boolean).join(' ') || '—' : '—'}
                </span>
                <span className="text-right">{textoResultado(r, wod.unidad_peso, t)}</span>
              </div>
              {r.notas && <p className="pl-8 text-xs whitespace-pre-line text-muted-foreground">{r.notas}</p>}
            </li>
          ))}
        </ol>
      )}
    </section>
  )
}
