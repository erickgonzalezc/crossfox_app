import { Flame, Target } from 'lucide-react'
import { useEffect, useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'

import { Aviso } from '@/components/formulario'
import { Button } from '@/components/ui/button'
import { supabase } from '@/lib/supabase'
import { useMembresia } from '@/sesion/contexto-membresia'

type Constancia = {
  clases_mes: number
  meta: number | null
  racha_semanas: number
  mejor_racha: number
  vino_esta_semana: boolean
  dias_quedan_mes: number
}

/**
 * F7-10, en Inicio: la racha de semanas seguidas viniendo al gym y las clases
 * del mes contra la meta que el atleta se puso. Todo sale de mi_constancia()
 * (la base cuenta las clases con asistencia marcada).
 */
export function TarjetaConstancia() {
  const { t } = useTranslation()
  const { gymId } = useMembresia()
  const [datos, setDatos] = useState<Constancia | null>(null)
  const [recargas, setRecargas] = useState(0)
  const [editando, setEditando] = useState(false)

  useEffect(() => {
    let vigente = true
    supabase.rpc('mi_constancia', { p_gym_id: gymId }).then(({ data, error }) => {
      if (vigente && !error && data) setDatos(data as Constancia)
    })
    return () => {
      vigente = false
    }
  }, [gymId, recargas])

  if (!datos) return null

  const { clases_mes: hechas, meta, racha_semanas: racha } = datos
  const faltan = meta ? Math.max(0, meta - hechas) : 0
  const avance = meta ? Math.min(1, hechas / meta) : 0

  return (
    <section className="flex flex-col gap-4 rounded-2xl border bg-card p-5">
      {/* La racha */}
      <div className="flex items-center gap-4">
        <span className="flex size-12 shrink-0 items-center justify-center rounded-full bg-primary/15 text-primary">
          <Flame className="size-7" aria-hidden />
        </span>
        <div className="flex flex-col gap-0.5">
          <span className="titulo text-2xl">
            {racha > 0 ? t('constancia.racha', { count: racha }) : t('constancia.sinRacha')}
          </span>
          <span className="text-sm text-muted-foreground">
            {racha > 0 && !datos.vino_esta_semana
              ? t('constancia.mantenla')
              : racha === 0
                ? t('constancia.empieza')
                : t('constancia.mejor', { count: Math.max(datos.mejor_racha, racha) })}
          </span>
        </div>
      </div>

      {/* El mes contra la meta */}
      <div className="flex flex-col gap-2 border-t pt-4">
        <div className="flex items-baseline justify-between gap-3">
          <span className="flex items-center gap-2 text-sm font-semibold">
            <Target aria-hidden className="size-4 text-primary" />
            {t('constancia.esteMes', { count: hechas })}
          </span>
          {meta && !editando && (
            <span className="text-sm text-muted-foreground">{t('constancia.deMeta', { meta })}</span>
          )}
        </div>
        {meta && !editando && (
          <>
            <div
              role="meter"
              aria-valuemin={0}
              aria-valuemax={meta}
              aria-valuenow={Math.min(hechas, meta)}
              aria-label={t('constancia.avanceAria', { hechas, meta })}
              className="h-2.5 overflow-hidden rounded-full bg-background"
            >
              <div className="h-full rounded-full bg-primary" style={{ width: `${avance * 100}%` }} />
            </div>
            <span className="text-sm text-muted-foreground">
              {faltan === 0
                ? t('constancia.cumplida')
                : t('constancia.faltan', { count: faltan, dias: datos.dias_quedan_mes })}
            </span>
          </>
        )}
        {editando ? (
          <EditarMeta
            meta={meta}
            onListo={() => {
              setEditando(false)
              setRecargas((n) => n + 1)
            }}
          />
        ) : (
          <button
            type="button"
            className="self-start text-sm font-semibold text-primary underline"
            onClick={() => setEditando(true)}
          >
            {t(meta ? 'constancia.cambiarMeta' : 'constancia.ponerMeta')}
          </button>
        )}
      </div>
    </section>
  )
}

function EditarMeta({ meta, onListo }: { meta: number | null; onListo: () => void }) {
  const { t } = useTranslation()
  const { gymId } = useMembresia()
  const [texto, setTexto] = useState(meta ? String(meta) : '12')
  const [ocupado, setOcupado] = useState(false)
  const [error, setError] = useState(false)

  async function guardar(clases: number | null) {
    setOcupado(true)
    setError(false)
    const { error: e } = await supabase.rpc('fijar_meta', { p_gym_id: gymId, p_clases_mes: clases })
    setOcupado(false)
    if (e) return setError(true)
    onListo()
  }

  function enviar(e: FormEvent) {
    e.preventDefault()
    const n = Number.parseInt(texto, 10)
    if (!Number.isInteger(n) || n < 1 || n > 31) return setError(true)
    void guardar(n)
  }

  return (
    <form onSubmit={enviar} className="flex flex-col gap-2">
      <label className="flex items-center gap-2 text-sm">
        <input
          type="number"
          inputMode="numeric"
          min={1}
          max={31}
          value={texto}
          onChange={(e) => setTexto(e.target.value)}
          className="h-10 w-20 rounded-[10px] border bg-background px-3 text-[15px]"
        />
        {t('constancia.clasesAlMes')}
      </label>
      {error && <Aviso tipo="error">{t('constancia.metaInvalida')}</Aviso>}
      <div className="flex flex-wrap gap-2">
        <Button type="submit" className="h-10 rounded-xl" disabled={ocupado} aria-busy={ocupado}>
          {t('constancia.guardarMeta')}
        </Button>
        {meta && (
          <Button type="button" variant="outline" className="h-10 rounded-xl" disabled={ocupado} onClick={() => void guardar(null)}>
            {t('constancia.quitarMeta')}
          </Button>
        )}
        <Button type="button" variant="ghost" className="h-10 rounded-xl" disabled={ocupado} onClick={onListo}>
          {t('constancia.cancelar')}
        </Button>
      </div>
    </form>
  )
}
