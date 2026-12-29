import { useEffect, useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Outlet, useParams } from 'react-router'

import { supabase } from '@/lib/supabase'
import { NoEncontrado } from '@/paginas/no-encontrado'
import { ACENTO_POR_DEFECTO, acentoLegible, aplicarAcento } from '@/tema/acento'
import { esFallaDeRed, guardarGym, leerGym } from '@/wod/sin-senal'
import { recordarGym } from './ultimo-gym'
import { GymContext, type Gym } from './contexto-gym'
import { esSlugValido } from './slug'

/**
 * Raíz de todas las rutas de un gym. Valida el slug, busca el gym en la base
 * y pone su identidad (nombre y color) a disposición de las pantallas.
 */
export function GymRaiz() {
  const { gym } = useParams()

  if (!esSlugValido(gym)) {
    return <NoEncontrado />
  }

  // key: al cambiar de gym se empieza de cero, sin mostrar el anterior.
  return <GymDeLaBase key={gym} slug={gym} />
}

type Carga =
  | { estado: 'cargando' }
  | { estado: 'listo'; gym: Gym }
  | { estado: 'no-existe' }
  | { estado: 'error' }

function GymDeLaBase({ slug }: { slug: string }) {
  const [carga, setCarga] = useState<Carga>({ estado: 'cargando' })

  useEffect(() => {
    let vigente = true
    supabase
      .rpc('gym_publico', { p_slug: slug })
      .then(({ data, error }) => {
        if (!vigente) return
        if (error) {
          // F4-08: sin señal, el gym que se guardó la última vez.
          const guardado = esFallaDeRed(error) ? leerGym(slug) : null
          setCarga(guardado ? { estado: 'listo', gym: guardado } : { estado: 'error' })
          return
        }
        const fila = data[0]
        if (!fila) return setCarga({ estado: 'no-existe' })
        const gym = { slug: fila.slug, nombre: fila.nombre, acento: acentoLegible(fila.acento), logoPath: fila.logo_path }
        guardarGym(gym)
        recordarGym(gym.slug)
        setCarga({ estado: 'listo', gym })
      })
    return () => {
      vigente = false
    }
  }, [slug])

  // El color del gym aplica mientras se está dentro de sus rutas.
  const acento = carga.estado === 'listo' ? carga.gym.acento : null
  useEffect(() => {
    if (!acento) return
    aplicarAcento(acento)
    return () => aplicarAcento(ACENTO_POR_DEFECTO)
  }, [acento])

  // F0-09: el título de la pestaña (y de la app instalada) es el nombre del gym.
  const nombre = carga.estado === 'listo' ? carga.gym.nombre : null
  useEffect(() => {
    if (!nombre) return
    const anterior = document.title
    document.title = nombre
    return () => {
      document.title = anterior
    }
  }, [nombre])

  switch (carga.estado) {
    case 'cargando':
      // Pantalla vacía y breve: evita mostrar un instante el color por defecto.
      return <div className="min-h-svh" aria-busy="true" />
    case 'no-existe':
      return <NoEncontrado />
    case 'error':
      return <ErrorDeCarga />
    case 'listo':
      return (
        <GymContext value={carga.gym}>
          <Outlet />
        </GymContext>
      )
  }
}

function ErrorDeCarga() {
  const { t } = useTranslation()

  return (
    <main className="flex min-h-svh flex-col items-center justify-center gap-2 p-4 text-center">
      <h1 className="titulo text-4xl">{t('errores.cargaGymTitulo')}</h1>
      <p className="text-muted-foreground">{t('errores.cargaGymDetalle')}</p>
    </main>
  )
}
