import { ChevronLeft, Download, Trash2 } from 'lucide-react'
import { useEffect, useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'

import { Aviso } from '@/components/formulario'
import { Button } from '@/components/ui/button'
import { formatearFecha } from '@/i18n/formato'
import { supabase } from '@/lib/supabase'
import { useGym } from '@/rutas/contexto-gym'
import { useRutasPerfil } from '@/rutas/rutas-perfil'
import { useMembresia } from '@/sesion/contexto-membresia'

type Solicitud = { estado: 'pendiente' | 'resuelta' | 'rechazada'; creada_en: string; motivo_rechazo: string | null }

/**
 * /{gym}/profile/personal-info (F1-17): el atleta descarga todos sus datos en este gym
 * y puede pedir que los borren. La eliminación la resuelve el admin.
 */
export function MisDatos() {
  const { t } = useTranslation()
  const gym = useGym()
  const rutasPerfil = useRutasPerfil()
  const membresia = useMembresia()
  const [solicitud, setSolicitud] = useState<Solicitud | null | undefined>(undefined)
  const [descargando, setDescargando] = useState(false)
  const [confirmando, setConfirmando] = useState(false)
  const [pidiendo, setPidiendo] = useState(false)
  const [error, setError] = useState(false)
  const [recargas, setRecargas] = useState(0)

  useEffect(() => {
    let vigente = true
    supabase
      .from('solicitudes_datos')
      .select('estado, creada_en, motivo_rechazo')
      .eq('miembro_id', membresia.id)
      .eq('tipo', 'eliminar')
      .order('creada_en', { ascending: false })
      .limit(1)
      .maybeSingle()
      .then(({ data }) => vigente && setSolicitud(data as Solicitud | null))
    return () => {
      vigente = false
    }
  }, [membresia.id, recargas])

  async function descargar() {
    setDescargando(true)
    setError(false)
    const { data, error } = await supabase.rpc('exportar_mis_datos', { p_gym_id: membresia.gymId })
    setDescargando(false)
    if (error) {
      setError(true)
      return
    }
    const archivo = new Blob([JSON.stringify(data, null, 2)], { type: 'application/json' })
    const enlace = document.createElement('a')
    enlace.href = URL.createObjectURL(archivo)
    enlace.download = `mis-datos-${gym.slug}-${new Date().toLocaleDateString('en-CA')}.json`
    enlace.click()
    URL.revokeObjectURL(enlace.href)
  }

  async function pedirEliminacion() {
    setPidiendo(true)
    setError(false)
    const { error } = await supabase.rpc('pedir_eliminacion', { p_gym_id: membresia.gymId })
    setPidiendo(false)
    setConfirmando(false)
    if (error) setError(true)
    else setRecargas((r) => r + 1)
  }

  return (
    <section className="mx-auto flex w-full max-w-md flex-col gap-5">
      <Link
        to={rutasPerfil.perfil}
        className="-mb-2 flex items-center gap-1 self-start text-sm font-semibold text-muted-foreground hover:text-foreground"
      >
        <ChevronLeft className="size-4" aria-hidden />
        {t('pantallas.perfil')}
      </Link>
      <h1 className="titulo text-[34px]">{t('misDatos.titulo')}</h1>

      <div className="flex flex-col gap-3 rounded-2xl border bg-card p-5">
        <h2 className="titulo text-2xl">{t('misDatos.descargarTitulo')}</h2>
        <p className="text-sm text-muted-foreground">{t('misDatos.descargarDetalle', { gym: gym.nombre })}</p>
        <Button className="h-12 rounded-xl font-bold" onClick={() => void descargar()} disabled={descargando}>
          <Download aria-hidden />
          {t(descargando ? 'auth.enviando' : 'misDatos.descargar')}
        </Button>
      </div>

      <div className="flex flex-col gap-3 rounded-2xl border bg-card p-5">
        <h2 className="titulo text-2xl">{t('misDatos.eliminarTitulo')}</h2>
        <p className="text-sm text-muted-foreground">{t('misDatos.eliminarDetalle', { gym: gym.nombre })}</p>

        {solicitud?.estado === 'pendiente' ? (
          <Aviso tipo="ok">{t('misDatos.pendiente', { fecha: formatearFecha(new Date(solicitud.creada_en)) })}</Aviso>
        ) : (
          <>
            {solicitud?.estado === 'rechazada' && (
              <Aviso tipo="error">{t('misDatos.rechazada', { motivo: solicitud.motivo_rechazo ?? '' })}</Aviso>
            )}
            {!confirmando ? (
              <Button
                variant="outline"
                className="h-12 rounded-xl"
                onClick={() => setConfirmando(true)}
                disabled={solicitud === undefined}
              >
                <Trash2 aria-hidden />
                {t('misDatos.eliminar')}
              </Button>
            ) : (
              <div role="alertdialog" aria-label={t('misDatos.eliminar')} className="flex flex-col gap-3 rounded-xl border border-alerta p-4">
                <p className="text-sm">{t('misDatos.eliminarConfirmar', { gym: gym.nombre })}</p>
                <div className="flex gap-2">
                  <Button variant="destructive" className="h-11 rounded-xl" onClick={() => void pedirEliminacion()} disabled={pidiendo}>
                    {t('misDatos.eliminarSi')}
                  </Button>
                  <Button variant="ghost" className="h-11 rounded-xl" onClick={() => setConfirmando(false)}>
                    {t('enlaceRegistro.cancelar')}
                  </Button>
                </div>
              </div>
            )}
          </>
        )}
      </div>

      {error && <Aviso tipo="error">{t('misDatos.error')}</Aviso>}
    </section>
  )
}
