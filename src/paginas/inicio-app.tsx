/** La raíz del sitio, sin gym. Cada atleta entra por el enlace de su gym (/{gym}). */
export function InicioApp() {
  return (
    <main className="flex min-h-svh flex-col items-center justify-center gap-2 p-4 text-center">
      <h1 className="text-3xl font-bold">CrossFit App</h1>
      <p className="text-muted-foreground">Entra con el enlace que te dio tu gym.</p>
    </main>
  )
}
