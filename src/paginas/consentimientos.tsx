import { ChevronLeft } from 'lucide-react'
import { useEffect, useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'

import { Aviso } from '@/components/formulario'
import { Button } from '@/components/ui/button'
import { formatearFecha } from '@/i18n/formato'
import { cargarMisConsentimientos, revocarConsentimiento, type MisConsentimientos } from '@/legal/consentimientos'
import { AceptarConsentimiento, TextoLegal } from '@/legal/texto-consentimiento'
import { idiomaLegal, TEXTOS_LEGALES, type TipoConsentimiento } from '@/legal/textos'
import { useRutasPerfil } from '@/rutas/rutas-perfil'
import { useMembresia } from '@/sesion/contexto-membresia'

const TIPOS: TipoConsentimiento[] = ['descargo', 'datos_salud', 'publicar_resultados']

type Carga = { estado: 'cargando' } | { estado: 'listo'; mios: MisConsentimientos } | { estado: 'error' }

/** /{gym}/profile/consents: qué aceptó el atleta, cuándo y qué versión. */
export function Consentimientos() {
  const { t } = useTranslation()
  const rutasPerfil = useRutasPerfil()
  const membresia = useMembresia()
  const [carga, setCarga] = useState<Carga>({ estado: 'cargando' })
  const [version, setVersion] = useState(0) // recargar después de aceptar o revocar

  useEffect(() => {
    let vigente = true
    cargarMisConsentimientos(membresia.id)
      .then((mios) => vigente && setCarga({ estado: 'listo', mios }))
      .catch(() => vigente && setCarga({ estado: 'error' }))
    return () => {
      vigente = false
    }
  }, [membresia.id, version])

  const recargar = () => setVersion((v) => v + 1)

  return (
    <section className="mx-auto flex w-full max-w-md flex-col gap-5">
      <Link
        to={rutasPerfil.perfil}
        className="-mb-2 flex items-center gap-1 self-start text-sm font-semibold text-muted-foreground hover:text-foreground"
      >
        <ChevronLeft className="size-4" aria-hidden />
        {t('pantallas.perfil')}
      </Link>
      <h1 className="titulo text-[34px]">{t('consentimientos.titulo')}</h1>
      {carga.estado === 'cargando' && <div className="h-96" aria-busy="true" />}
      {carga.estado === 'error' && <Aviso tipo="error">{t('consentimientos.errorCargar')}</Aviso>}
      {carga.estado === 'listo' &&
        TIPOS.map((tipo) =>
          carga.mios[tipo] ? (
            <Aceptado key={tipo} tipo={tipo} aceptadoEn={carga.mios[tipo].aceptadoEn} alRevocar={recargar} />
          ) : (
            <AceptarConsentimiento key={tipo} tipo={tipo} alAceptar={recargar} />
          ),
        )}
    </section>
  )
}

function Aceptado({
  tipo,
  aceptadoEn,
  alRevocar,
}: {
  tipo: TipoConsentimiento
  aceptadoEn: string
  alRevocar: () => void
}) {
  const { t, i18n } = useTranslation()
  const membresia = useMembresia()
  const texto = TEXTOS_LEGALES[tipo]
  const [verTexto, setVerTexto] = useState(false)
  const [confirmando, setConfirmando] = useState(false)
  const [ocupado, setOcupado] = useState(false)
  const [error, setError] = useState(false)

  async function revocar() {
    setOcupado(true)
    setError(false)
    try {
      if (tipo === 'descargo') return
      await revocarConsentimiento(membresia.gymId, tipo)
      alRevocar()
    } catch {
      setError(true)
      setOcupado(false)
    }
  }

  return (
    <section className="flex flex-col gap-3 rounded-2xl border bg-card p-5">
      <h2 className="titulo text-2xl">{texto.titulo[idiomaLegal(i18n.resolvedLanguage)]}</h2>
      <p className="text-sm text-exito">
        {t('consentimientos.aceptadoEl', { fecha: formatearFecha(new Date(aceptadoEn)), version: texto.version })}
      </p>
      {verTexto && <TextoLegal tipo={tipo} />}
      <div className="flex flex-wrap gap-2">
        <Button variant="outline" className="h-11 rounded-xl" onClick={() => setVerTexto(!verTexto)}>
          {t(verTexto ? 'consentimientos.ocultarTexto' : 'consentimientos.verTexto')}
        </Button>
        {tipo !== 'descargo' && !confirmando && (
          <Button variant="ghost" className="h-11 rounded-xl" onClick={() => setConfirmando(true)}>
            {t('consentimientos.revocar')}
          </Button>
        )}
      </div>
      {confirmando && (
        <div role="alertdialog" aria-label={t('consentimientos.revocar')} className="flex flex-col gap-3 rounded-xl border border-alerta p-4">
          <p className="text-sm">
            {t(tipo === 'publicar_resultados' ? 'consentimientos.revocarPublicarConfirmar' : 'consentimientos.revocarConfirmar')}
          </p>
          <div className="flex gap-2">
            <Button variant="destructive" className="h-11 rounded-xl" onClick={() => void revocar()} disabled={ocupado}>
              {t('consentimientos.revocarSi')}
            </Button>
            <Button variant="ghost" className="h-11 rounded-xl" onClick={() => setConfirmando(false)}>
              {t('enlaceRegistro.cancelar')}
            </Button>
          </div>
        </div>
      )}
      {error && <Aviso tipo="error">{t('consentimientos.error')}</Aviso>}
    </section>
  )
}
