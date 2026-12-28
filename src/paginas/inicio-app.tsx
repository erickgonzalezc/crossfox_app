import { useTranslation } from 'react-i18next'

import { SelectorIdioma } from '@/i18n/selector-idioma'

/** La raíz del sitio, sin gym. Cada atleta entra por el enlace de su gym (/{gym}). */
export function InicioApp() {
  const { t } = useTranslation()

  return (
    <main className="flex min-h-svh flex-col items-center justify-center gap-2 p-4 text-center">
      <SelectorIdioma className="absolute top-4 right-4" />
      <h1 className="text-3xl font-bold">{t('app.nombre')}</h1>
      <p className="text-muted-foreground">{t('app.entraConEnlace')}</p>
    </main>
  )
}
