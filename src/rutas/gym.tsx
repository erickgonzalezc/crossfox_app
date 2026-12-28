import { Outlet, useParams } from 'react-router'

import { NoEncontrado } from '@/paginas/no-encontrado'
import { GymContext } from './contexto-gym'
import { esSlugValido } from './slug'

/**
 * Raíz de todas las rutas de un gym. Valida el slug y lo pone a disposición
 * de las pantallas. Un slug inválido o reservado muestra "no encontrado".
 */
export function GymRaiz() {
  const { gym } = useParams()

  if (!esSlugValido(gym)) {
    return <NoEncontrado />
  }

  return (
    <GymContext value={{ slug: gym }}>
      <Outlet />
    </GymContext>
  )
}
