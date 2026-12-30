import { useEffect, useState } from 'react'
import { useTranslation } from 'react-i18next'

import { Aviso, Campo } from '@/components/formulario'
import { Button } from '@/components/ui/button'
import { formatearFecha } from '@/i18n/formato'
import { supabase } from '@/lib/supabase'
import { borrarFoto } from '@/perfil/foto'
import { useMembresia } from '@/sesion/contexto-membresia'

type Pendiente = {
  id: string
  creada_en: string
  miembro: { id: string; nombre: string; apellidos: string; foto_path: string | null } | null
}

/**
 * Solicitudes de eliminación de datos pendientes (F1-17), en el panel del
 * admin (Gestión). La Ley 8968 pide responder pronto: se muestra desde cuándo
 * esperan. Sin pendientes, una tarjeta tranquila lo dice (F6-13).
 */
export function SolicitudesDatos() {
  const { t } = useTranslation()
  const { gymId } = useMembresia()
  const [pendientes, setPendientes] = useState<Pendiente[] | null>(null)
  const [recargas, setRecargas] = useState(0)

  useEffect(() => {
    let vigente = true
    supabase
      .from('solicitudes_datos')
      .select('id, creada_en, miembro:miembros!solicitudes_datos_gym_id_miembro_id_fkey(id, nombre, apellidos, foto_path)')
      .eq('gym_id', gymId)
      .eq('tipo', 'eliminar')
      .eq('estado', 'pendiente')
      .order('creada_en')
      .then(({ data }) => vigente && setPendientes((data ?? []) as unknown as Pendiente[]))
    return () => {
      vigente = false
    }
  }, [gymId, recargas])

  if (pendientes === null) return null
  if (pendientes.length === 0) {
    return (
      <section className="flex max-w-xl flex-col gap-1 rounded-2xl border bg-card p-5">
        <h2 className="titulo text-2xl">{t('solicitudesDatos.titulo')}</h2>
        <p className="text-sm text-muted-foreground">{t('solicitudesDatos.ninguna')}</p>
      </section>
    )
  }

  return (
    <section className="flex max-w-xl flex-col gap-4 rounded-2xl border border-alerta bg-card p-5">
      <div className="flex flex-col gap-1">
        <h2 className="titulo text-2xl">{t('solicitudesDatos.titulo')}</h2>
        <p className="text-sm text-muted-foreground">{t('solicitudesDatos.detalle')}</p>
      </div>
      <ul className="flex flex-col divide-y">
        {pendientes.map((p) => (
          <FilaSolicitud key={p.id} solicitud={p} alResolver={() => setRecargas((r) => r + 1)} />
        ))}
      </ul>
    </section>
  )
}

function FilaSolicitud({ solicitud, alResolver }: { solicitud: Pendiente; alResolver: () => void }) {
  const { t } = useTranslation()
  const [modo, setModo] = useState<'nada' | 'aprobar' | 'rechazar'>('nada')
  const [motivo, setMotivo] = useState('')
  const [ocupado, setOcupado] = useState(false)
  const [error, setError] = useState(false)
  const nombre = `${solicitud.miembro?.nombre ?? ''} ${solicitud.miembro?.apellidos ?? ''}`.trim() || t('equipo.sinNombre')

  async function resolver(aprobar: boolean) {
    setOcupado(true)
    setError(false)
    // La foto vive en Storage: se borra con su API antes de borrar los datos.
    if (aprobar && solicitud.miembro?.foto_path) await borrarFoto(solicitud.miembro.foto_path)
    const { error } = await supabase.rpc('resolver_eliminacion', {
      p_solicitud_id: solicitud.id,
      p_aprobar: aprobar,
      p_motivo: aprobar ? undefined : motivo.trim(),
    })
    setOcupado(false)
    if (error) setError(true)
    else alResolver()
  }

  return (
    <li className="flex flex-col gap-3 py-3">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <span>
          <span className="block font-semibold">{nombre}</span>
          <span className="text-sm text-muted-foreground">
            {t('solicitudesDatos.desde', { fecha: formatearFecha(new Date(solicitud.creada_en)) })}
          </span>
        </span>
        {modo === 'nada' && (
          <span className="flex gap-2">
            <Button variant="destructive" className="h-10 rounded-xl" onClick={() => setModo('aprobar')}>
              {t('solicitudesDatos.aprobar')}
            </Button>
            <Button variant="ghost" className="h-10 rounded-xl" onClick={() => setModo('rechazar')}>
              {t('solicitudesDatos.rechazar')}
            </Button>
          </span>
        )}
      </div>

      {modo === 'aprobar' && (
        <div role="alertdialog" aria-label={t('solicitudesDatos.aprobar')} className="flex flex-col gap-3 rounded-xl border border-alerta p-4">
          <p className="text-sm">{t('solicitudesDatos.aprobarConfirmar', { nombre })}</p>
          <div className="flex gap-2">
            <Button variant="destructive" className="h-11 rounded-xl" onClick={() => void resolver(true)} disabled={ocupado}>
              {t('solicitudesDatos.aprobarSi')}
            </Button>
            <Button variant="ghost" className="h-11 rounded-xl" onClick={() => setModo('nada')}>
              {t('enlaceRegistro.cancelar')}
            </Button>
          </div>
        </div>
      )}

      {modo === 'rechazar' && (
        <div className="flex flex-col gap-3 rounded-xl border p-4">
          <Campo
            etiqueta={t('solicitudesDatos.motivo')}
            placeholder={t('solicitudesDatos.motivoEjemplo')}
            maxLength={300}
            value={motivo}
            onChange={(e) => setMotivo(e.target.value)}
          />
          <div className="flex gap-2">
            <Button className="h-11 rounded-xl" onClick={() => void resolver(false)} disabled={ocupado || motivo.trim().length < 3}>
              {t('solicitudesDatos.rechazarSi')}
            </Button>
            <Button variant="ghost" className="h-11 rounded-xl" onClick={() => setModo('nada')}>
              {t('enlaceRegistro.cancelar')}
            </Button>
          </div>
        </div>
      )}

      {error && <Aviso tipo="error">{t('equipo.error')}</Aviso>}
    </li>
  )
}
