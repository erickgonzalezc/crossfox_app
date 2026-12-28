import { useState } from 'react'
import { useTranslation } from 'react-i18next'

import { Aviso, BotonPrincipal } from '@/components/formulario'
import { useGym } from '@/rutas/contexto-gym'
import { useMembresia } from '@/sesion/contexto-membresia'
import { aceptarConsentimiento } from './consentimientos'
import { conGym, idiomaLegal, TEXTOS_LEGALES, type TipoConsentimiento } from './textos'

/** El texto legal completo, en el idioma de la app. */
export function TextoLegal({ tipo }: { tipo: TipoConsentimiento }) {
  const { i18n } = useTranslation()
  const gym = useGym()
  const idioma = idiomaLegal(i18n.resolvedLanguage)
  return (
    <div className="flex flex-col gap-3 text-sm leading-relaxed text-muted-foreground">
      {TEXTOS_LEGALES[tipo].parrafos[idioma].map((parrafo) => (
        <p key={parrafo}>{conGym(parrafo, gym.nombre)}</p>
      ))}
    </div>
  )
}

/** Muestra un texto legal y lo acepta con la casilla marcada (F1-08). */
export function AceptarConsentimiento({ tipo, alAceptar }: { tipo: TipoConsentimiento; alAceptar: () => void }) {
  const { t, i18n } = useTranslation()
  const gym = useGym()
  const membresia = useMembresia()
  const idioma = idiomaLegal(i18n.resolvedLanguage)
  const texto = TEXTOS_LEGALES[tipo]
  const [marcado, setMarcado] = useState(false)
  const [ocupado, setOcupado] = useState(false)
  const [error, setError] = useState(false)

  async function aceptar() {
    setOcupado(true)
    setError(false)
    try {
      await aceptarConsentimiento(membresia.gymId, tipo)
      alAceptar()
    } catch {
      setError(true)
    }
    setOcupado(false)
  }

  return (
    <section className="flex flex-col gap-4 rounded-2xl border bg-card p-5">
      <h2 className="titulo text-2xl">{texto.titulo[idioma]}</h2>
      <TextoLegal tipo={tipo} />
      <label className="flex items-start gap-3 text-sm font-semibold">
        <input
          type="checkbox"
          checked={marcado}
          onChange={(e) => setMarcado(e.target.checked)}
          className="mt-0.5 size-5 shrink-0 accent-primary"
        />
        {conGym(texto.acepto[idioma], gym.nombre)}
      </label>
      {error && <Aviso tipo="error">{t('consentimientos.error')}</Aviso>}
      <BotonPrincipal onClick={() => void aceptar()} disabled={!marcado} ocupado={ocupado} textoOcupado={t('auth.enviando')}>
        {t('consentimientos.aceptar')}
      </BotonPrincipal>
      <p className="text-xs text-muted-foreground">{t('consentimientos.version', { version: texto.version })}</p>
    </section>
  )
}
