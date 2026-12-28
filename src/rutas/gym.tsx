import { useEffect } from 'react'
import { Outlet, useParams } from 'react-router'

import { NoEncontrado } from '@/paginas/no-encontrado'
import { ACENTO_POR_DEFECTO, aplicarAcento } from '@/tema/acento'
import { GymContext, type Gym } from './contexto-gym'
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

  return <GymConIdentidad slug={gym} />
}

function GymConIdentidad({ slug }: { slug: string }) {
  // F1-02: el acento vendrá de la configuración del gym en la base.
  const gym: Gym = { slug, acento: ACENTO_POR_DEFECTO }

  // El color del gym aplica mientras se está dentro de sus rutas.
  useEffect(() => {
    aplicarAcento(gym.acento)
    return () => aplicarAcento(ACENTO_POR_DEFECTO)
  }, [gym.acento])

  return (
    <GymContext value={gym}>
      <Outlet />
    </GymContext>
  )
}
