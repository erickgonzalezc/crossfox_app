import { Pencil, Trash2, Trophy } from 'lucide-react'
import { useEffect, useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'

import { AreaTexto, Aviso, Campo } from '@/components/formulario'
import { Button } from '@/components/ui/button'
import { supabase } from '@/lib/supabase'
import { cn } from '@/lib/utils'
import { useMembresia } from '@/sesion/contexto-membresia'

import {
  COLUMNAS_RESULTADO,
  formatearTiempo,
  leerTiempo,
  MARCADOR_MAX,
  NOTAS_MAX,
  textoResultado,
  type Escala,
  type Resultado,
} from './resultado'
import type { Wod } from './wod'

/** Cómo se anota según el formato del WOD. */
type Modo = 'tiempo' | 'rondas' | 'marcador'

function modoInicial(wod: Wod, r: Resultado | null): Modo {
  if (r) return r.tiempo_seg != null ? 'tiempo' : r.rondas != null || r.reps != null ? 'rondas' : r.marcador ? 'marcador' : 'tiempo'
  return wod.formato === 'for_time' ? 'tiempo' : wod.formato === 'amrap' ? 'rondas' : 'marcador'
}

const texto = (n: number | null) => (n == null ? '' : String(n))
const entero = (s: string) => (s.trim() === '' ? null : Number.parseInt(s, 10))

/**
 * F7-01, bajo el WOD del día: el atleta anota su resultado. Lo que pide
 * depende del formato: For Time, el tiempo (o rondas y reps si no terminó en
 * el time cap); AMRAP, rondas y reps; EMOM u otro, un marcador libre. Siempre
 * puede sumar el peso, Rx o Scaled y notas. Solo lo ven él, coach y admin (F7-02).
 */
export function MiResultado({ wod }: { wod: Wod }) {
  const { t } = useTranslation()
  const { id: miembroId } = useMembresia()
  const [resultado, setResultado] = useState<Resultado | null | undefined>(undefined)
  const [editando, setEditando] = useState(false)

  useEffect(() => {
    let vigente = true
    supabase
      .from('resultados')
      .select(COLUMNAS_RESULTADO)
      .eq('wod_id', wod.id)
      .eq('miembro_id', miembroId)
      .maybeSingle()
      .then(({ data, error }) => vigente && setResultado(error ? null : data))
    return () => {
      vigente = false
    }
  }, [wod.id, miembroId])

  if (resultado === undefined) return null

  if (editando || !resultado)
    return (
      <FormularioResultado
        key={resultado?.id ?? 'nuevo'}
        wod={wod}
        resultado={resultado}
        abierto={editando}
        onAbrir={() => setEditando(true)}
        onCancelar={() => setEditando(false)}
        onGuardado={(r) => {
          setResultado(r)
          setEditando(false)
        }}
      />
    )

  async function borrar() {
    if (!resultado || !window.confirm(t('resultado.confirmarBorrar'))) return
    const { error } = await supabase.rpc('borrar_resultado', { p_resultado_id: resultado.id })
    if (!error) setResultado(null)
  }

  return (
    <section className="flex flex-col gap-2 rounded-xl border border-primary/40 bg-primary/5 p-3">
      <div className="flex items-center justify-between gap-2">
        <h4 className="flex items-center gap-2 text-sm font-semibold">
          <Trophy aria-hidden className="size-4 text-primary" />
          {t('resultado.miResultado')}
        </h4>
        <div className="flex gap-1">
          <Button variant="ghost" className="size-9 p-0" aria-label={t('resultado.editar')} onClick={() => setEditando(true)}>
            <Pencil aria-hidden />
          </Button>
          <Button variant="ghost" className="size-9 p-0" aria-label={t('resultado.borrar')} onClick={borrar}>
            <Trash2 aria-hidden />
          </Button>
        </div>
      </div>
      <p className="titulo text-xl">{textoResultado(resultado, wod.unidad_peso, t)}</p>
      {resultado.notas && <p className="text-sm whitespace-pre-line text-muted-foreground">{resultado.notas}</p>}
    </section>
  )
}

function FormularioResultado({
  wod,
  resultado,
  abierto,
  onAbrir,
  onCancelar,
  onGuardado,
}: {
  wod: Wod
  resultado: Resultado | null
  abierto: boolean
  onAbrir: () => void
  onCancelar: () => void
  onGuardado: (r: Resultado) => void
}) {
  const { t } = useTranslation()
  const [modo, setModo] = useState<Modo>(() => modoInicial(wod, resultado))
  const [tiempo, setTiempo] = useState(resultado?.tiempo_seg != null ? formatearTiempo(resultado.tiempo_seg) : '')
  const [rondas, setRondas] = useState(texto(resultado?.rondas ?? null))
  const [reps, setReps] = useState(texto(resultado?.reps ?? null))
  const [marcador, setMarcador] = useState(resultado?.marcador ?? '')
  const [peso, setPeso] = useState(texto(resultado?.peso ?? null))
  const [escala, setEscala] = useState<Escala>(resultado?.escala === 'scaled' ? 'scaled' : 'rx')
  const [notas, setNotas] = useState(resultado?.notas ?? '')
  const [ocupado, setOcupado] = useState(false)
  const [aviso, setAviso] = useState<'tiempo' | 'vacio' | 'error' | null>(null)

  // Sin resultado y sin abrir: un solo botón, para no cargar la pantalla.
  if (!abierto && !resultado)
    return (
      <Button variant="outline" className="h-11 rounded-xl" onClick={onAbrir}>
        <Trophy aria-hidden />
        {t('resultado.anotar')}
      </Button>
    )

  async function guardar(evento: FormEvent) {
    evento.preventDefault()
    setAviso(null)
    let tiempoSeg: number | null = null
    if (modo === 'tiempo') {
      tiempoSeg = leerTiempo(tiempo)
      if (tiempoSeg == null) return setAviso('tiempo')
    }
    const datos = {
      tiempo_seg: tiempoSeg,
      rondas: modo === 'rondas' ? entero(rondas) : null,
      reps: modo === 'rondas' ? entero(reps) : null,
      marcador: modo === 'marcador' ? marcador.trim() || null : null,
      peso: peso.trim() === '' ? null : Number(peso.replace(',', '.')),
    }
    if (Object.values(datos).every((v) => v == null)) return setAviso('vacio')

    setOcupado(true)
    const { data: id, error } = await supabase.rpc('guardar_resultado', {
      p_wod_id: wod.id,
      p_escala: escala,
      p_tiempo_seg: datos.tiempo_seg,
      p_rondas: datos.rondas,
      p_reps: datos.reps,
      p_peso: datos.peso,
      p_marcador: datos.marcador,
      p_notas: notas.trim(),
    })
    setOcupado(false)
    if (error || !id) return setAviso(error?.hint === 'resultado_vacio' ? 'vacio' : 'error')
    onGuardado({ id, wod_id: wod.id, escala, notas: notas.trim(), ...datos })
  }

  const unidad = wod.unidad_peso === 'lb' ? 'lb' : 'kg'
  const modos: Modo[] = wod.formato === 'for_time' ? ['tiempo', 'rondas'] : []

  return (
    <form onSubmit={guardar} className="flex flex-col gap-3 rounded-xl border p-3">
      <h4 className="flex items-center gap-2 text-sm font-semibold">
        <Trophy aria-hidden className="size-4 text-primary" />
        {t('resultado.miResultado')}
      </h4>

      {/* For Time: terminó (tiempo) o lo cortó el time cap (rondas y reps). */}
      {modos.length > 0 && (
        <div className="grid grid-cols-2 gap-2">
          {modos.map((m) => (
            <Opcion key={m} activa={modo === m} onClick={() => setModo(m)}>
              {t(m === 'tiempo' ? 'resultado.termine' : 'resultado.noTermine')}
            </Opcion>
          ))}
        </div>
      )}

      {modo === 'tiempo' && (
        <Campo
          etiqueta={t('resultado.tiempo')}
          ayuda={t('resultado.tiempoAyuda')}
          inputMode="numeric"
          placeholder="5:12"
          value={tiempo}
          onChange={(e) => setTiempo(e.target.value)}
        />
      )}
      {modo === 'rondas' && (
        <div className="grid grid-cols-2 gap-3">
          <Campo
            etiqueta={t('resultado.rondas')}
            type="number"
            inputMode="numeric"
            min={0}
            max={1000}
            value={rondas}
            onChange={(e) => setRondas(e.target.value)}
          />
          <Campo
            etiqueta={t('resultado.reps')}
            type="number"
            inputMode="numeric"
            min={0}
            max={10000}
            value={reps}
            onChange={(e) => setReps(e.target.value)}
          />
        </div>
      )}
      {modo === 'marcador' && (
        <Campo
          etiqueta={t('resultado.marcador')}
          ayuda={t('resultado.marcadorAyuda')}
          maxLength={MARCADOR_MAX}
          value={marcador}
          onChange={(e) => setMarcador(e.target.value)}
        />
      )}

      <Campo
        etiqueta={t('resultado.peso', { unidad })}
        ayuda={t('resultado.pesoAyuda')}
        type="number"
        inputMode="decimal"
        min={0}
        max={1000}
        step="0.5"
        value={peso}
        onChange={(e) => setPeso(e.target.value)}
      />

      <div className="grid grid-cols-2 gap-2" role="group" aria-label={t('resultado.escala')}>
        {(['rx', 'scaled'] as const).map((e) => (
          <Opcion key={e} activa={escala === e} onClick={() => setEscala(e)}>
            {t(e === 'rx' ? 'wod.rx' : 'wod.scaled')}
          </Opcion>
        ))}
      </div>

      <AreaTexto
        etiqueta={t('resultado.notas')}
        maxLength={NOTAS_MAX}
        rows={2}
        value={notas}
        onChange={(e) => setNotas(e.target.value)}
      />

      {aviso && (
        <Aviso tipo="error">
          {t(aviso === 'tiempo' ? 'resultado.errorTiempo' : aviso === 'vacio' ? 'resultado.errorVacio' : 'resultado.errorGuardar')}
        </Aviso>
      )}

      <div className="flex gap-2">
        <Button type="submit" className="h-11 flex-1 rounded-xl" disabled={ocupado} aria-busy={ocupado}>
          {t(ocupado ? 'resultado.guardando' : 'resultado.guardar')}
        </Button>
        <Button type="button" variant="outline" className="h-11 rounded-xl" onClick={onCancelar}>
          {t('resultado.cancelar')}
        </Button>
      </div>
    </form>
  )
}

function Opcion({ activa, onClick, children }: { activa: boolean; onClick: () => void; children: string }) {
  return (
    <button
      type="button"
      aria-pressed={activa}
      onClick={onClick}
      className={cn(
        'h-10 rounded-xl border px-3 text-sm',
        activa ? 'border-primary bg-primary/10 font-semibold' : 'text-muted-foreground',
      )}
    >
      {children}
    </button>
  )
}
