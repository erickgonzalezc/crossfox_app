import { useTranslation } from 'react-i18next'
import { Navigate } from 'react-router'

import { SelectorIdioma } from '@/i18n/selector-idioma'
import { ultimoGym } from '@/rutas/ultimo-gym'

/** La raíz del sitio, sin gym. Cada atleta entra por el enlace de su gym (/{gym}). */
export function InicioApp() {
  const { t } = useTranslation()
  // F0-09: la app instalada abre aquí; va directo al gym que se usó la última vez.
  const gym = ultimoGym()
  if (gym) return <Navigate to={`/${gym}`} replace />

  return (
    <main className="flex min-h-svh flex-col items-center justify-center gap-2 p-4 text-center">
      <SelectorIdioma className="absolute top-4 right-4" />
      <img src="/marca/logo.png" alt="" className="h-40 w-auto" />
      <h1 className="titulo text-4xl">{t('app.nombre')}</h1>
      <p className="text-muted-foreground">{t('app.entraConEnlace')}</p>
    </main>
  )
}
