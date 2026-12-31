import { Check, Copy, RefreshCw, Share2 } from 'lucide-react'
import { useEffect, useState } from 'react'
import { useTranslation } from 'react-i18next'

import { Aviso } from '@/components/formulario'
import { Button } from '@/components/ui/button'
import { formatearFecha } from '@/i18n/formato'
import { supabase } from '@/lib/supabase'
import { cn } from '@/lib/utils'
import { useGym } from '@/rutas/contexto-gym'
import { rutasAtleta } from '@/rutas/rutas'
import { useMembresia } from '@/sesion/contexto-membresia'
import { AnunciosAdmin } from './anuncios-admin'
import { AvisoPagosPendientes } from './pagos'
import { Penalizaciones } from './penalizaciones'
import { Resumen } from './resumen'
import { Retencion } from './retencion'
import { SolicitudesDatos } from './solicitudes-datos'

/**
 * /{gym}/admin/management (F6-13). Lo que el admin atiende fuera de las clases:
 * el resumen del mes (F6-01), la retención por cohorte (F6-10), los pagos por revisar, los anuncios (F6-08), las solicitudes de datos, las penalizaciones por
 * no-show (F6-14) y el enlace de registro, cada uno en su pestaña (F6-15).
 * El coach no la ve en el menú; si llega por la dirección, ve el aviso.
 */
const PESTANAS = ['resumen', 'retencion', 'pagos', 'anuncios', 'penalizaciones', 'datos', 'registro'] as const
type Pestana = (typeof PESTANAS)[number]

export function Gestion() {
  const { t } = useTranslation()
  const membresia = useMembresia()
  const [pestana, setPestana] = useState<Pestana>('resumen')

  if (!membresia.roles.includes('admin')) {
    return <Aviso tipo="error">{t('equipo.soloAdmin')}</Aviso>
  }

  return (
    <div className="flex flex-col gap-6">
      <h1 className="titulo text-[34px]">{t('pantallas.gestion')}</h1>

      <div className="-mx-1 flex gap-2 overflow-x-auto px-1 pb-1" role="tablist" aria-label={t('pantallas.gestion')}>
        {PESTANAS.map((p) => (
          <button
            key={p}
            type="button"
            role="tab"
            aria-selected={pestana === p}
            onClick={() => setPestana(p)}
            className={cn(
              'h-10 shrink-0 rounded-full border px-4 text-sm font-semibold',
              pestana === p ? 'border-primary bg-primary text-primary-foreground' : 'text-muted-foreground',
            )}
          >
            {t(`gestion.pestanas.${p}`)}
          </button>
        ))}
      </div>

      {pestana === 'resumen' && <Resumen />}
      {pestana === 'retencion' && <Retencion />}
      {pestana === 'pagos' && <AvisoPagosPendientes />}
      {pestana === 'anuncios' && <AnunciosAdmin />}
      {pestana === 'penalizaciones' && <Penalizaciones />}
      {pestana === 'datos' && <SolicitudesDatos />}
      {pestana === 'registro' && <EnlaceRegistro />}
    </div>
  )
}

type Carga =
  | { estado: 'cargando' }
  | { estado: 'listo'; codigo: string | null; rotadoEn: string | null }
  | { estado: 'error' }

/**
 * El enlace que el admin comparte para que los atletas creen su cuenta (F1-11).
 * Cambiar el código invalida el enlace anterior para cuentas nuevas.
 */
function EnlaceRegistro() {
  const { t } = useTranslation()
  const gym = useGym()
  const { gymId } = useMembresia()
  const [carga, setCarga] = useState<Carga>({ estado: 'cargando' })
  const [confirmando, setConfirmando] = useState(false)
  const [rotando, setRotando] = useState(false)
  const [copiado, setCopiado] = useState(false)
  const [errorAccion, setErrorAccion] = useState(false)

  useEffect(() => {
    let vigente = true
    Promise.all([
      supabase.rpc('mi_codigo_registro', { p_gym_id: gymId }),
      supabase.from('gyms').select('codigo_rotado_en').eq('id', gymId).single(),
    ]).then(([codigo, gymFila]) => {
      if (!vigente) return
      if (codigo.error || gymFila.error) setCarga({ estado: 'error' })
      else setCarga({ estado: 'listo', codigo: codigo.data, rotadoEn: gymFila.data.codigo_rotado_en })
    })
    return () => {
      vigente = false
    }
  }, [gymId])

  async function rotar() {
    setRotando(true)
    setErrorAccion(false)
    const { data, error } = await supabase.rpc('rotar_codigo_registro', { p_gym_id: gymId })
    if (error) setErrorAccion(true)
    else setCarga({ estado: 'listo', codigo: data, rotadoEn: new Date().toISOString() })
    setRotando(false)
    setConfirmando(false)
    setCopiado(false)
  }

  const enlace =
    carga.estado === 'listo' && carga.codigo
      ? `${window.location.origin}${rutasAtleta.registro(gym.slug, carga.codigo)}`
      : null

  async function copiar() {
    if (!enlace) return
    try {
      await navigator.clipboard.writeText(enlace)
      setCopiado(true)
    } catch {
      setErrorAccion(true)
    }
  }

  const puedeCompartir = typeof navigator.share === 'function'
  const compartir = () => {
    if (!enlace) return
    const texto = t('enlaceRegistro.mensajeCompartir', { gym: gym.nombre })
    navigator.share({ title: gym.nombre, text: texto, url: enlace }).catch(() => {}) // cerrar el menú no es un error
  }

  return (
    <section className="flex max-w-xl flex-col gap-4 rounded-2xl border bg-card p-5">
      <div className="flex flex-col gap-1">
        <h2 className="titulo text-2xl">{t('enlaceRegistro.titulo')}</h2>
        <p className="text-sm text-muted-foreground">{t('enlaceRegistro.detalle')}</p>
      </div>

      {carga.estado === 'cargando' && <div className="h-24" aria-busy="true" />}
      {carga.estado === 'error' && <Aviso tipo="error">{t('enlaceRegistro.error')}</Aviso>}

      {carga.estado === 'listo' && !carga.codigo && (
        <>
          <p className="text-sm">{t('enlaceRegistro.sinCodigo')}</p>
          <Button className="h-11 rounded-xl font-bold" onClick={() => void rotar()} disabled={rotando}>
            {t('enlaceRegistro.crear')}
          </Button>
        </>
      )}

      {carga.estado === 'listo' && carga.codigo && enlace && (
        <>
          <div className="flex flex-col gap-1.5">
            <span className="text-xs font-semibold text-muted-foreground">{t('enlaceRegistro.codigo')}</span>
            <span className="font-mono text-2xl font-bold tracking-[0.2em]">{carga.codigo}</span>
            <span className="text-sm break-all text-muted-foreground">{enlace}</span>
            {carga.rotadoEn && (
              <span className="text-xs text-muted-foreground">
                {t('enlaceRegistro.cambiadoEl', { fecha: formatearFecha(new Date(carga.rotadoEn)) })}
              </span>
            )}
          </div>

          <div className="flex flex-wrap gap-2">
            <Button className="h-11 rounded-xl font-bold" onClick={() => void copiar()}>
              {copiado ? <Check aria-hidden /> : <Copy aria-hidden />}
              {t(copiado ? 'enlaceRegistro.copiado' : 'enlaceRegistro.copiar')}
            </Button>
            {puedeCompartir && (
              <Button variant="outline" className="h-11 rounded-xl" onClick={compartir}>
                <Share2 aria-hidden />
                {t('enlaceRegistro.compartir')}
              </Button>
            )}
            {!confirmando && (
              <Button variant="ghost" className="h-11 rounded-xl" onClick={() => setConfirmando(true)}>
                <RefreshCw aria-hidden />
                {t('enlaceRegistro.rotar')}
              </Button>
            )}
          </div>

          {confirmando && (
            <div
              role="alertdialog"
              aria-label={t('enlaceRegistro.rotar')}
              className="flex flex-col gap-3 rounded-xl border border-alerta p-4"
            >
              <p className="text-sm">{t('enlaceRegistro.rotarConfirmar')}</p>
              <div className="flex gap-2">
                <Button variant="destructive" className="h-11 rounded-xl" onClick={() => void rotar()} disabled={rotando}>
                  {t('enlaceRegistro.rotarSi')}
                </Button>
                <Button variant="ghost" className="h-11 rounded-xl" onClick={() => setConfirmando(false)}>
                  {t('enlaceRegistro.cancelar')}
                </Button>
              </div>
            </div>
          )}
        </>
      )}

      {errorAccion && <Aviso tipo="error">{t('enlaceRegistro.error')}</Aviso>}
    </section>
  )
}
