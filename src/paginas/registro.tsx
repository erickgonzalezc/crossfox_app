import { useEffect, useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'
import { Link, Navigate, useSearchParams } from 'react-router'

import { Aviso, BotonPrincipal, Campo, PantallaAcceso } from '@/components/formulario'
import { supabase } from '@/lib/supabase'
import { useGym } from '@/rutas/contexto-gym'
import { rutasAtleta } from '@/rutas/rutas'
import { useSesion } from '@/sesion/contexto-sesion'
import { CLAVE_MINIMA, errorAuth, type ErrorAuth } from '@/sesion/errores-auth'
import { leerInvitacion, verInvitacion } from '@/sesion/invitacion'

type Codigo =
  | { estado: 'verificando' }
  | { estado: 'pedir'; invalido: boolean }
  | { estado: 'valido'; codigo: string }
  | { estado: 'invitacion'; token: string; correo: string }

/** El código como lo guarda la base: sin espacios y en mayúsculas. */
const normalizar = (codigo: string) => codigo.replace(/\s/g, '').toUpperCase()

/**
 * /{gym}/registro: crea la cuenta, solo con el código vigente del gym (F1-11).
 * El enlace que comparte el admin trae el código (?codigo=...); sin él, la
 * pantalla lo pide primero. Supabase envía un correo de confirmación (o, si
 * la confirmación está apagada, abre la sesión de una vez); al entrar por
 * primera vez, /entrar une la cuenta al gym como atleta pendiente.
 */
export function Registro() {
  const gym = useGym()
  const sesion = useSesion()
  const [parametros] = useSearchParams()
  const codigoEnlace = normalizar(parametros.get('codigo') ?? '')
  // Con una invitación de coach guardada (F1-04) no hace falta el código del gym.
  const [invitacion] = useState(() => leerInvitacion(gym.slug))
  const [codigo, setCodigo] = useState<Codigo>(
    codigoEnlace || invitacion ? { estado: 'verificando' } : { estado: 'pedir', invalido: false },
  )

  const comprobar = (candidato: string) =>
    supabase
      .rpc('codigo_registro_valido', { p_slug: gym.slug, p_codigo: candidato })
      .then(({ data }) => (data ? { estado: 'valido', codigo: candidato } : { estado: 'pedir', invalido: true }) as Codigo)

  function verificar(candidato: string) {
    setCodigo({ estado: 'verificando' })
    void comprobar(candidato).then(setCodigo)
  }

  useEffect(() => {
    let vigente = true
    // El estado ya empieza en 'verificando' cuando hay invitación o el enlace trae el código.
    if (invitacion) {
      void verInvitacion(gym.slug, invitacion)
        .catch(() => null)
        .then((inv) => {
          if (!vigente) return
          if (inv) setCodigo({ estado: 'invitacion', token: invitacion, correo: inv.correo })
          else if (codigoEnlace) void comprobar(codigoEnlace).then((c) => vigente && setCodigo(c))
          else setCodigo({ estado: 'pedir', invalido: false })
        })
    } else if (codigoEnlace) {
      void comprobar(codigoEnlace).then((c) => vigente && setCodigo(c))
    }
    return () => {
      vigente = false
    }
    // Solo al abrir el enlace.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [])

  if (sesion.estado === 'con-sesion') {
    return <Navigate to={rutasAtleta.entrar(gym.slug)} replace />
  }
  if (codigo.estado === 'verificando') {
    return <div className="min-h-svh" aria-busy="true" />
  }
  if (codigo.estado === 'pedir') {
    return <PedirCodigo inicial={codigoEnlace} invalido={codigo.invalido} alEnviar={verificar} />
  }
  if (codigo.estado === 'invitacion') {
    return <FormularioRegistro codigo="" invitacion={codigo.token} correoInvitado={codigo.correo} />
  }
  return <FormularioRegistro codigo={codigo.codigo} />
}

function PedirCodigo({
  inicial,
  invalido,
  alEnviar,
}: {
  inicial: string
  invalido: boolean
  alEnviar: (codigo: string) => void
}) {
  const { t } = useTranslation()
  const gym = useGym()
  const [codigo, setCodigo] = useState(inicial)

  function enviar(evento: FormEvent) {
    evento.preventDefault()
    alEnviar(normalizar(codigo))
  }

  return (
    <PantallaAcceso gym={gym.nombre} titulo={t('auth.registroTitulo')}>
      <p className="text-muted-foreground">{t('auth.codigoDetalle', { gym: gym.nombre })}</p>
      <form onSubmit={enviar} className="flex flex-col gap-4">
        <Campo
          etiqueta={t('auth.codigo')}
          autoComplete="off"
          autoCapitalize="characters"
          spellCheck={false}
          required
          maxLength={40}
          value={codigo}
          onChange={(e) => setCodigo(e.target.value)}
          className="font-mono tracking-widest uppercase"
        />
        {invalido && <Aviso tipo="error">{t('auth.codigoInvalido', { gym: gym.nombre })}</Aviso>}
        <BotonPrincipal type="submit">{t('auth.continuar')}</BotonPrincipal>
      </form>
      <EnlaceEntrar />
    </PantallaAcceso>
  )
}

function EnlaceEntrar() {
  const { t } = useTranslation()
  const gym = useGym()
  return (
    <p className="text-center text-sm text-muted-foreground">
      {t('auth.conCuenta')}{' '}
      <Link to={rutasAtleta.entrar(gym.slug)} className="font-semibold text-primary">
        {t('auth.irEntrar')}
      </Link>
    </p>
  )
}

function FormularioRegistro({
  codigo,
  invitacion,
  correoInvitado,
}: {
  codigo: string
  invitacion?: string
  correoInvitado?: string
}) {
  const { t } = useTranslation()
  const gym = useGym()
  const [nombre, setNombre] = useState('')
  const [apellidos, setApellidos] = useState('')
  const [correo, setCorreo] = useState(correoInvitado ?? '')
  const [clave, setClave] = useState('')
  const [ocupado, setOcupado] = useState(false)
  const [error, setError] = useState<ErrorAuth | null>(null)
  const [enviado, setEnviado] = useState(false)

  async function enviar(evento: FormEvent) {
    evento.preventDefault()
    if (clave.length < CLAVE_MINIMA) {
      setError('claveDebil')
      return
    }
    setOcupado(true)
    setError(null)
    const { data, error } = await supabase.auth.signUp({
      email: correo.trim(),
      password: clave,
      options: {
        emailRedirectTo: `${window.location.origin}${rutasAtleta.entrar(gym.slug)}`,
        // /entrar usa estos datos para unir la cuenta al gym la primera vez.
        data: {
          nombre: nombre.trim(),
          apellidos: apellidos.trim(),
          registro_gym: gym.slug,
          registro_codigo: codigo,
          ...(invitacion ? { registro_invitacion: invitacion } : {}),
        },
      },
    })
    if (error) {
      setError(errorAuth(error))
    } else if (data.session) {
      // Sin confirmación por correo (versión de prueba), Supabase ya abre la
      // sesión: Registro pasa solo a /entrar, que une la cuenta al gym.
      return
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
            readOnly={!!correoInvitado} // la invitación es para ese correo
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

      <EnlaceEntrar />
    </PantallaAcceso>
  )
}
