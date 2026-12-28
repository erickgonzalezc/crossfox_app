import { Navigate, Outlet } from 'react-router'

import { useSesion } from '@/sesion/contexto-sesion'
import { useGym } from './contexto-gym'
import { rutasAtleta } from './rutas'

/**
 * Las secciones de atleta y admin piden la sesión iniciada; sin ella llevan a
 * /{gym}/entrar. Es experiencia, no seguridad: los datos los protege RLS.
 */
export function RequiereSesion() {
  const sesion = useSesion()
  const { slug } = useGym()

  if (sesion.estado === 'cargando') {
    return <div className="min-h-svh" aria-busy="true" />
  }
  if (sesion.estado === 'sin-sesion') {
    return <Navigate to={rutasAtleta.entrar(slug)} replace />
  }
  return <Outlet />
}
