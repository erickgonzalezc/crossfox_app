import { useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'

import { Aviso, BotonPrincipal, Campo, PantallaAcceso } from '@/components/formulario'
import { supabase } from '@/lib/supabase'
import { useGym } from '@/rutas/contexto-gym'
import { rutasAtleta } from '@/rutas/rutas'
import { errorAuth, type ErrorAuth } from '@/sesion/errores-auth'

/**
 * /{gym}/recuperar: pide el correo y Supabase envía un enlace que lleva a
 * /{gym}/nueva-clave con una sesión de recuperación.
 */
export function Recuperar() {
  const { t } = useTranslation()
  const gym = useGym()
  const [correo, setCorreo] = useState('')
  const [ocupado, setOcupado] = useState(false)
  const [error, setError] = useState<ErrorAuth | null>(null)
  const [enviado, setEnviado] = useState(false)

  async function enviar(evento: FormEvent) {
    evento.preventDefault()
    setOcupado(true)
    setError(null)
    const { error } = await supabase.auth.resetPasswordForEmail(correo.trim(), {
      redirectTo: `${window.location.origin}${rutasAtleta.nuevaClave(gym.slug)}`,
    })
    // Supabase responde igual si el correo no tiene cuenta, para no revelar
    // qué correos existen; el mensaje tampoco lo dice.
    if (error) setError(errorAuth(error))
    else setEnviado(true)
    setOcupado(false)
  }

  return (
    <PantallaAcceso gym={gym.nombre} titulo={t('auth.recuperarTitulo')}>
      {enviado ? (
        <Aviso tipo="ok">{t('auth.recuperarEnviado', { correo: correo.trim() })}</Aviso>
      ) : (
        <form onSubmit={enviar} className="flex flex-col gap-4">
          <p className="text-muted-foreground">{t('auth.recuperarDetalle')}</p>
          <Campo
            etiqueta={t('auth.correo')}
            type="email"
            autoComplete="email"
            inputMode="email"
            required
            value={correo}
            onChange={(e) => setCorreo(e.target.value)}
          />
          {error && <Aviso tipo="error">{t(`auth.errores.${error}`)}</Aviso>}
          <BotonPrincipal type="submit" ocupado={ocupado} textoOcupado={t('auth.enviando')}>
            {t('auth.enviarEnlace')}
          </BotonPrincipal>
        </form>
      )}
      <p className="text-center text-sm">
        <Link to={rutasAtleta.entrar(gym.slug)} className="font-semibold text-primary">
          {t('auth.volverEntrar')}
        </Link>
      </p>
    </PantallaAcceso>
  )
}
