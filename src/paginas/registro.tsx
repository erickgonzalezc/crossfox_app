import { useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'
import { Link, Navigate } from 'react-router'

import { Aviso, BotonPrincipal, Campo, PantallaAcceso } from '@/components/formulario'
import { supabase } from '@/lib/supabase'
import { useGym } from '@/rutas/contexto-gym'
import { rutasAtleta } from '@/rutas/rutas'
import { useSesion } from '@/sesion/contexto-sesion'
import { errorAuth, type ErrorAuth } from '@/sesion/errores-auth'

const CLAVE_MINIMA = 8

/**
 * /{gym}/registro: crea la cuenta. Supabase envía un correo de confirmación;
 * al entrar por primera vez, /entrar la une a este gym como atleta pendiente.
 */
export function Registro() {
  const { t } = useTranslation()
  const gym = useGym()
  const sesion = useSesion()
  const [nombre, setNombre] = useState('')
  const [apellidos, setApellidos] = useState('')
  const [correo, setCorreo] = useState('')
  const [clave, setClave] = useState('')
  const [ocupado, setOcupado] = useState(false)
  const [error, setError] = useState<ErrorAuth | null>(null)
  const [enviado, setEnviado] = useState(false)

  if (sesion.estado === 'con-sesion') {
    return <Navigate to={rutasAtleta.entrar(gym.slug)} replace />
  }

  async function enviar(evento: FormEvent) {
    evento.preventDefault()
    if (clave.length < CLAVE_MINIMA) {
      setError('claveDebil')
      return
    }
    setOcupado(true)
    setError(null)
    const { error } = await supabase.auth.signUp({
      email: correo.trim(),
      password: clave,
      options: {
        emailRedirectTo: `${window.location.origin}${rutasAtleta.entrar(gym.slug)}`,
        data: { nombre: nombre.trim(), apellidos: apellidos.trim(), registro_gym: gym.slug },
      },
    })
    if (error) {
      setError(errorAuth(error))
    } else {
      // Si el correo ya tenía cuenta, Supabase responde igual (para no revelar
      // qué correos existen), así que el mensaje es el mismo en ambos casos.
      setEnviado(true)
    }
    setOcupado(false)
  }

  return (
    <PantallaAcceso gym={gym.nombre} titulo={t('auth.registroTitulo')}>
      {enviado ? (
        <Aviso tipo="ok">{t('auth.registroEnviado', { correo: correo.trim() })}</Aviso>
      ) : (
        <form onSubmit={enviar} className="flex flex-col gap-4">
          <div className="grid grid-cols-2 gap-3">
            <Campo
              etiqueta={t('auth.nombre')}
              autoComplete="given-name"
              required
              maxLength={80}
              value={nombre}
              onChange={(e) => setNombre(e.target.value)}
            />
            <Campo
              etiqueta={t('auth.apellidos')}
              autoComplete="family-name"
              required
              maxLength={80}
              value={apellidos}
              onChange={(e) => setApellidos(e.target.value)}
            />
          </div>
          <Campo
            etiqueta={t('auth.correo')}
            type="email"
            autoComplete="email"
            inputMode="email"
            required
            value={correo}
            onChange={(e) => setCorreo(e.target.value)}
          />
          <Campo
            etiqueta={t('auth.clave')}
            ayuda={t('auth.claveAyuda')}
            type="password"
            autoComplete="new-password"
            required
            minLength={CLAVE_MINIMA}
            value={clave}
            onChange={(e) => setClave(e.target.value)}
          />
          {error && <Aviso tipo="error">{t(`auth.errores.${error}`)}</Aviso>}
          <BotonPrincipal type="submit" ocupado={ocupado} textoOcupado={t('auth.enviando')}>
            {t('auth.registroBoton')}
          </BotonPrincipal>
        </form>
      )}

      <p className="text-center text-sm text-muted-foreground">
        {t('auth.conCuenta')}{' '}
        <Link to={rutasAtleta.entrar(gym.slug)} className="font-semibold text-primary">
          {t('auth.irEntrar')}
        </Link>
      </p>
    </PantallaAcceso>
  )
}
