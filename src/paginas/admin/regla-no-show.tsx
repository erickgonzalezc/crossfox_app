import { useEffect, useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'

import { Aviso, Campo } from '@/components/formulario'
import { Button } from '@/components/ui/button'
import { supabase } from '@/lib/supabase'
import { useMembresia } from '@/sesion/contexto-membresia'

import { NO_SHOW_HORAS_POR_DEFECTO } from './no-show'

/**
 * F5-02: cuántas horas después del inicio de la clase se cierra solo el pase
 * de lista. Desde F5-12, si nadie pasó lista las reservas quedan como asistió;
 * si el staff marcó a alguien, las sin marcar pasan a no-show. Se guarda en
 * gyms.configuracion.no_show_auto_horas (1 a 24) y la usa la tarea programada
 * de la base.
 */
export function ReglaNoShow() {
  const { t } = useTranslation()
  const { gymId } = useMembresia()
  const [configuracion, setConfiguracion] = useState<Record<string, unknown> | null>(null)
  const [horas, setHoras] = useState('')
  const [aviso, setAviso] = useState<'ok' | 'error' | null>(null)
  const [ocupado, setOcupado] = useState(false)

  useEffect(() => {
    let vigente = true
    supabase
      .from('gyms')
      .select('configuracion')
      .eq('id', gymId)
      .single()
      .then(({ data }) => {
        if (!vigente || !data) return
        const config = data.configuracion as Record<string, unknown>
        setConfiguracion(config)
        setHoras(String(config.no_show_auto_horas ?? NO_SHOW_HORAS_POR_DEFECTO))
      })
    return () => {
      vigente = false
    }
  }, [gymId])

  if (!configuracion) return null

  async function guardar(evento: FormEvent) {
    evento.preventDefault()
    if (!configuracion) return
    setAviso(null)
    setOcupado(true)
    const siguiente = { ...configuracion, no_show_auto_horas: Number(horas) }
    const { error } = await supabase.from('gyms').update({ configuracion: siguiente }).eq('id', gymId)
    setOcupado(false)
    if (error) {
      setAviso('error')
      return
    }
    setConfiguracion(siguiente)
    setAviso('ok')
  }

  return (
    <form onSubmit={guardar} className="flex max-w-2xl flex-col gap-3 rounded-2xl border bg-card p-5">
      <div className="flex flex-col gap-1">
        <h2 className="titulo text-2xl">{t('noShow.titulo')}</h2>
        <p className="text-sm text-muted-foreground">{t('noShow.detalle')}</p>
      </div>
      <Campo
        etiqueta={t('noShow.horas')}
        ayuda={t('noShow.horasAyuda')}
        type="number"
        inputMode="numeric"
        min={1}
        max={24}
        required
        value={horas}
        onChange={(e) => {
          setHoras(e.target.value)
          setAviso(null)
        }}
      />
      <Button type="submit" className="h-10 w-fit rounded-xl font-bold" disabled={ocupado} aria-busy={ocupado}>
        {t('noShow.guardar')}
      </Button>
      {aviso === 'ok' && <p className="text-sm text-exito">{t('equipo.guardado')}</p>}
      {aviso === 'error' && <Aviso tipo="error">{t('noShow.error')}</Aviso>}
    </form>
  )
}
