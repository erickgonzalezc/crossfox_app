import { Plus } from 'lucide-react'
import { useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'

import { Aviso, Campo } from '@/components/formulario'
import { Button } from '@/components/ui/button'
import { supabase } from '@/lib/supabase'
import { cn } from '@/lib/utils'
import { useMembresia } from '@/sesion/contexto-membresia'

export type TipoClase = { id: string; nombre: string; color: string; activo: boolean }

/**
 * Los tipos de clase del gym (CrossFit, Open Gym, Personal...): los usan los
 * planes para limitar qué clases permiten y el horario para cada clase
 * (F2-01, F3-01). El admin los crea, desactiva y reactiva.
 */
export function TiposClase({ tipos, alCambiar }: { tipos: TipoClase[]; alCambiar: () => void }) {
  const { t } = useTranslation()
  const { gymId } = useMembresia()
  const [nombre, setNombre] = useState('')
  const [color, setColor] = useState('#e11d48')
  const [aviso, setAviso] = useState<'repetido' | 'error' | null>(null)

  async function agregar(evento: FormEvent) {
    evento.preventDefault()
    setAviso(null)
    const { error } = await supabase.from('tipos_clase').insert({ gym_id: gymId, nombre: nombre.trim(), color })
    if (error) {
      setAviso(error.code === '23505' ? 'repetido' : 'error')
      return
    }
    setNombre('')
    alCambiar()
  }

  async function cambiarActivo(tipo: TipoClase) {
    setAviso(null)
    const { error } = await supabase.from('tipos_clase').update({ activo: !tipo.activo }).eq('id', tipo.id)
    if (error) {
      setAviso('error')
      return
    }
    alCambiar()
  }

  return (
    <section className="flex flex-col gap-3 rounded-2xl border bg-card p-5">
      <div className="flex flex-col gap-1">
        <h2 className="titulo text-2xl">{t('planes.tiposTitulo')}</h2>
        <p className="text-sm text-muted-foreground">{t('planes.tiposDetalle')}</p>
      </div>

      {tipos.length > 0 && (
        <ul className="flex flex-col divide-y">
          {tipos.map((tc) => (
            <li key={tc.id} className="flex items-center justify-between gap-3 py-2.5">
              <span className={cn('flex items-center gap-2 text-sm', !tc.activo && 'text-muted-foreground')}>
                <span aria-hidden className="size-2.5 rounded-full" style={{ backgroundColor: tc.color }} />
                {tc.nombre}
                {!tc.activo && ` · ${t('planes.tipoDesactivado')}`}
              </span>
              <Button variant="ghost" className="h-9 rounded-xl" onClick={() => void cambiarActivo(tc)}>
                {t(tc.activo ? 'planes.desactivar' : 'planes.reactivar')}
              </Button>
            </li>
          ))}
        </ul>
      )}

      <form onSubmit={agregar} className="flex items-end gap-2">
        <div className="flex-1">
          <Campo
            etiqueta={t('planes.tipoNuevo')}
            placeholder={t('planes.tipoEjemplo')}
            required
            maxLength={40}
            value={nombre}
            onChange={(e) => setNombre(e.target.value)}
          />
        </div>
        <label className="flex flex-col gap-1.5 text-sm font-semibold">
          {t('planes.color')}
          <input
            type="color"
            value={color}
            onChange={(e) => setColor(e.target.value)}
            className="h-11 w-14 rounded-[10px] border bg-background px-1"
          />
        </label>
        <Button type="submit" className="h-11 rounded-xl font-bold">
          <Plus aria-hidden />
          {t('planes.agregar')}
        </Button>
      </form>
      {aviso === 'repetido' && <Aviso tipo="error">{t('planes.tipoRepetido')}</Aviso>}
      {aviso === 'error' && <Aviso tipo="error">{t('planes.error')}</Aviso>}
    </section>
  )
}
