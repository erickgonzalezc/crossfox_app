import { useEffect, useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Link, useNavigate, useSearchParams } from 'react-router'

import { Aviso, BotonPrincipal, PantallaAcceso } from '@/components/formulario'
import { Button, buttonVariants } from '@/components/ui/button'
import { supabase } from '@/lib/supabase'
import { useGym } from '@/rutas/contexto-gym'
import { rutasAtleta } from '@/rutas/rutas'
import { useSesion } from '@/sesion/contexto-sesion'
import { guardarInvitacion, olvidarInvitacion, verInvitacion, type InvitacionPublica } from '@/sesion/invitacion'

type Carga = { estado: 'cargando' } | { estado: 'lista'; invitacion: InvitacionPublica } | { estado: 'no-sirve' }

/**
 * /{gym}/invitacion?token=...: el enlace que el admin envía a un coach (F1-04).
 * Sin sesión, guarda el token y ofrece crear la cuenta o entrar; al entrar,
 * /entrar acepta la invitación. Con sesión, se acepta aquí mismo.
 */
export function Invitacion() {
  const { t } = useTranslation()
  const gym = useGym()
  const sesion = useSesion()
  const navegar = useNavigate()
  const [parametros] = useSearchParams()
  const token = parametros.get('token') ?? ''
  const [carga, setCarga] = useState<Carga>({ estado: 'cargando' })
  const [aceptando, setAceptando] = useState(false)
  const [error, setError] = useState(false)

  useEffect(() => {
    let vigente = true
    verInvitacion(gym.slug, token)
      .then((invitacion) => {
        if (!vigente) return
        if (invitacion) {
          guardarInvitacion(gym.slug, token)
          setCarga({ estado: 'lista', invitacion })
        } else {
          olvidarInvitacion(gym.slug)
          setCarga({ estado: 'no-sirve' })
        }
      })
      .catch(() => vigente && setCarga({ estado: 'no-sirve' }))
    return () => {
      vigente = false
    }
  }, [gym.slug, token])

  if (carga.estado === 'cargando' || sesion.estado === 'cargando') {
    return <div className="min-h-svh" aria-busy="true" />
  }

  if (carga.estado === 'no-sirve') {
    return (
      <PantallaAcceso gym={gym.nombre} titulo={t('invitacion.titulo')}>
        <Aviso tipo="error">{t('invitacion.noSirve', { gym: gym.nombre })}</Aviso>
      </PantallaAcceso>
    )
  }

  const { invitacion } = carga
  const roles = invitacion.roles
    .filter((r) => r !== 'atleta')
    .map((r) => t(`equipo.roles.${r as 'admin' | 'coach'}`))
    .join(' y ')
  const correoSesion = sesion.estado === 'con-sesion' ? (sesion.sesion.user.email ?? '').toLowerCase() : null

  async function aceptar() {
    setAceptando(true)
    setError(false)
    const { error } = await supabase.rpc('aceptar_invitacion', { p_slug: gym.slug, p_token: token })
    if (error) {
      setError(true)
      setAceptando(false)
      return
    }
    olvidarInvitacion(gym.slug)
    // /entrar carga la membresía nueva y lleva a la sección que corresponde.
    void navegar(rutasAtleta.entrar(gym.slug), { replace: true })
  }

  return (
    <PantallaAcceso gym={gym.nombre} titulo={t('invitacion.titulo')}>
      <p>{t('invitacion.detalle', { gym: gym.nombre, roles: roles || t('equipo.roles.atleta') })}</p>
      <p className="text-sm text-muted-foreground">{t('invitacion.paraCorreo', { correo: invitacion.correo })}</p>

      {correoSesion === null && (
        <>
          <Link
            to={rutasAtleta.registro(gym.slug)}
            className={buttonVariants({ className: 'h-13 w-full rounded-[14px] text-[15px] font-bold' })}
          >
            {t('invitacion.crearCuenta')}
          </Link>
          <Link to={rutasAtleta.entrar(gym.slug)} className={buttonVariants({ variant: 'outline', className: 'h-11 rounded-xl' })}>
            {t('invitacion.yaTengoCuenta')}
          </Link>
        </>
      )}

      {correoSesion !== null && correoSesion === invitacion.correo && (
        <BotonPrincipal onClick={() => void aceptar()} ocupado={aceptando} textoOcupado={t('auth.enviando')}>
          {t('invitacion.aceptar')}
        </BotonPrincipal>
      )}

      {correoSesion !== null && correoSesion !== invitacion.correo && (
        <>
          <Aviso tipo="error">{t('invitacion.otraCuenta', { correo: invitacion.correo, actual: correoSesion })}</Aviso>
          <Button variant="outline" className="h-11 rounded-xl" onClick={() => void supabase.auth.signOut()}>
            {t('auth.otraCuenta')}
          </Button>
        </>
      )}

      {error && <Aviso tipo="error">{t('invitacion.error')}</Aviso>}
    </PantallaAcceso>
  )
}
