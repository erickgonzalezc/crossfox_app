import { ShieldCheck } from 'lucide-react'
import { useEffect, useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'

import { Aviso, Campo } from '@/components/formulario'
import { Button } from '@/components/ui/button'
import { fechaHoy, formatearDia, sumarDias } from '@/i18n/formato'
import { supabase } from '@/lib/supabase'
import { useMembresia } from '@/sesion/contexto-membresia'

type Penalizacion = {
  id: string
  miembro_id: string
  fecha: string
  levantada_en: string | null
  levantada_por: string | null
  motivo_levantamiento: string | null
}
type Persona = { id: string; nombre: string; apellidos: string | null }

/** Cuántos días atrás se muestra el historial. */
const HISTORIAL_DIAS = 30

const nombreCompleto = (p: Persona | undefined) => (p ? [p.nombre, p.apellidos].filter(Boolean).join(' ') : '—')

/**
 * F5-04: las penalizaciones por no-show (F5-03) del gym. El admin levanta una
 * vigente con un motivo; no se borra, queda en el historial con quién la
 * levantó y por qué. La base quita además la reserva de la falta y devuelve
 * la clase del paquete, así el atleta puede reservar otra ese mismo día.
 */
export function Penalizaciones() {
  const { t } = useTranslation()
  const { gymId } = useMembresia()
  const [hoy] = useState(fechaHoy)
  const [datos, setDatos] = useState<{ penas: Penalizacion[]; personas: Persona[] } | null>(null)
  const [errorCarga, setErrorCarga] = useState(false)
  const [recargas, setRecargas] = useState(0)

  useEffect(() => {
    let vigente = true
    Promise.all([
      supabase
        .from('penalizaciones')
        .select('id, miembro_id, fecha, levantada_en, levantada_por, motivo_levantamiento')
        .eq('gym_id', gymId)
        .gte('fecha', sumarDias(hoy, -HISTORIAL_DIAS))
        .order('fecha', { ascending: false })
        .order('creado_en', { ascending: false }),
      supabase.from('miembros').select('id, nombre, apellidos').eq('gym_id', gymId),
    ]).then(([p, m]) => {
      if (!vigente) return
      if (p.error || m.error) return setErrorCarga(true)
      setDatos({ penas: p.data, personas: m.data })
    })
    return () => {
      vigente = false
    }
  }, [gymId, hoy, recargas])

  if (errorCarga) return <Aviso tipo="error">{t('penalizaciones.errorCarga')}</Aviso>
  if (!datos) return null

  const porId = new Map(datos.personas.map((p) => [p.id, p]))
  const vigentes = datos.penas.filter((p) => !p.levantada_en && p.fecha >= hoy)
  const historial = datos.penas.filter((p) => p.levantada_en || p.fecha < hoy)

  return (
    <section className="flex flex-col gap-3 rounded-2xl border bg-card p-5">
      <div className="flex flex-col gap-1">
        <h2 className="titulo text-2xl">{t('penalizaciones.titulo')}</h2>
        <p className="text-sm text-muted-foreground">{t('penalizaciones.detalle')}</p>
      </div>

      {vigentes.length === 0 ? (
        <p className="text-sm text-muted-foreground">{t('penalizaciones.ninguna')}</p>
      ) : (
        <ul className="flex flex-col divide-y">
          {vigentes.map((p) => (
            <FilaVigente
              key={p.id}
              pena={p}
              nombre={nombreCompleto(porId.get(p.miembro_id))}
              alLevantar={() => setRecargas((n) => n + 1)}
            />
          ))}
        </ul>
      )}

      {historial.length > 0 && (
        <details className="text-sm">
          <summary className="cursor-pointer font-semibold">
            {t('penalizaciones.historial', { count: historial.length, dias: HISTORIAL_DIAS })}
          </summary>
          <ul className="mt-2 flex flex-col divide-y">
            {historial.map((p) => (
              <li key={p.id} className="flex flex-col gap-0.5 py-2">
                <span>
                  <span className="font-semibold">{nombreCompleto(porId.get(p.miembro_id))}</span>
                  <span className="text-muted-foreground"> · {formatearDia(p.fecha)}</span>
                </span>
                <span className="text-muted-foreground">
                  {p.levantada_en
                    ? t('penalizaciones.levantadaPor', {
                        nombre: nombreCompleto(porId.get(p.levantada_por ?? '')),
                        motivo: p.motivo_levantamiento,
                      })
                    : t('penalizaciones.cumplida')}
                </span>
              </li>
            ))}
          </ul>
        </details>
      )}
    </section>
  )
}

function FilaVigente({ pena, nombre, alLevantar }: { pena: Penalizacion; nombre: string; alLevantar: () => void }) {
  const { t } = useTranslation()
  const [abierto, setAbierto] = useState(false)
  const [motivo, setMotivo] = useState('')
  const [ocupado, setOcupado] = useState(false)
  const [error, setError] = useState(false)

  async function levantar(evento: FormEvent) {
    evento.preventDefault()
    setOcupado(true)
    setError(false)
    const { error } = await supabase.rpc('levantar_penalizacion', { p_penalizacion_id: pena.id, p_motivo: motivo })
    setOcupado(false)
    if (error) return setError(true)
    alLevantar()
  }

  return (
    <li className="flex flex-col gap-2 py-2.5">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <span className="text-sm">
          <span className="font-semibold">{nombre}</span>
          <span className="text-muted-foreground"> · {t('penalizaciones.sinReservar', { fecha: formatearDia(pena.fecha) })}</span>
        </span>
        {!abierto && (
          <Button variant="outline" className="h-9 rounded-full" onClick={() => setAbierto(true)}>
            <ShieldCheck aria-hidden />
            {t('penalizaciones.levantar')}
          </Button>
        )}
      </div>
      {abierto && (
        <form onSubmit={levantar} className="flex flex-col gap-2">
          <Campo
            etiqueta={t('penalizaciones.motivo')}
            ayuda={t('penalizaciones.motivoAyuda')}
            required
            maxLength={300}
            value={motivo}
            onChange={(e) => setMotivo(e.target.value)}
          />
          <span className="flex gap-2">
            <Button type="button" variant="outline" className="h-9 rounded-full" disabled={ocupado} onClick={() => setAbierto(false)}>
              {t('penalizaciones.volver')}
            </Button>
            <Button type="submit" className="h-9 rounded-full" disabled={ocupado || !motivo.trim()} aria-busy={ocupado}>
              {t('penalizaciones.confirmar')}
            </Button>
          </span>
          {error && <Aviso tipo="error">{t('penalizaciones.error')}</Aviso>}
        </form>
      )}
    </li>
  )
}
