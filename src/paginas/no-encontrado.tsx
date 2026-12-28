import { isRouteErrorResponse, useRouteError } from 'react-router'

export function NoEncontrado() {
  return (
    <main className="flex min-h-svh flex-col items-center justify-center gap-2 p-4 text-center">
      <h1 className="text-2xl font-bold">Página no encontrada</h1>
      <p className="text-muted-foreground">Revisa la dirección o pide el enlace de tu gym.</p>
    </main>
  )
}

/** Se muestra si una pantalla falla al cargar o al dibujarse. */
export function ErrorDeRuta() {
  const error = useRouteError()

  if (isRouteErrorResponse(error) && error.status === 404) {
    return <NoEncontrado />
  }

  return (
    <main className="flex min-h-svh flex-col items-center justify-center gap-2 p-4 text-center">
      <h1 className="text-2xl font-bold">Algo salió mal</h1>
      <p className="text-muted-foreground">Recarga la página. Si el problema sigue, avísale al gym.</p>
    </main>
  )
}
