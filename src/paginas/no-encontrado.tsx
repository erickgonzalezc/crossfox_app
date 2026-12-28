import { useTranslation } from 'react-i18next'
import { isRouteErrorResponse, useRouteError } from 'react-router'

export function NoEncontrado() {
  const { t } = useTranslation()

  return (
    <main className="flex min-h-svh flex-col items-center justify-center gap-2 p-4 text-center">
      <h1 className="text-2xl font-bold">{t('errores.noEncontradaTitulo')}</h1>
      <p className="text-muted-foreground">{t('errores.noEncontradaDetalle')}</p>
    </main>
  )
}

/** Se muestra si una pantalla falla al cargar o al dibujarse. */
export function ErrorDeRuta() {
  const { t } = useTranslation()
  const error = useRouteError()

  if (isRouteErrorResponse(error) && error.status === 404) {
    return <NoEncontrado />
  }

  return (
    <main className="flex min-h-svh flex-col items-center justify-center gap-2 p-4 text-center">
      <h1 className="text-2xl font-bold">{t('errores.generalTitulo')}</h1>
      <p className="text-muted-foreground">{t('errores.generalDetalle')}</p>
    </main>
  )
}
