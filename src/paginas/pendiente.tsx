import { useTranslation } from 'react-i18next'

import { useGym } from '@/rutas/contexto-gym'
import type es from '@/i18n/textos/es.json'

export type Pantalla = keyof typeof es.pantallas

/** Marcador de una pantalla que todavía no existe. Cada ticket lo reemplaza por la pantalla real. */
export function Pendiente({ pantalla, ticket }: { pantalla: Pantalla; ticket: string }) {
  const { t } = useTranslation()
  const { slug } = useGym()

  return (
    <section className="flex flex-col gap-2">
      <h1 className="text-2xl font-bold">{t(`pantallas.${pantalla}`)}</h1>
      <p className="text-muted-foreground">{t('pendiente.detalle', { gym: slug, ticket })}</p>
    </section>
  )
}
