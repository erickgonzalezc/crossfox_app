import { useGym } from '@/rutas/contexto-gym'

/** Marcador de una pantalla que todavía no existe. Cada ticket lo reemplaza por la pantalla real. */
export function Pendiente({ titulo, ticket }: { titulo: string; ticket: string }) {
  const { slug } = useGym()

  return (
    <section className="flex flex-col gap-2">
      <h1 className="text-2xl font-bold">{titulo}</h1>
      <p className="text-muted-foreground">
        Gym: <span className="font-mono">{slug}</span> · Pantalla pendiente ({ticket}).
      </p>
    </section>
  )
}
