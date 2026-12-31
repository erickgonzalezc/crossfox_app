import type { ReactNode } from 'react'

import { cn } from '@/lib/utils'

/**
 * Pestañas en píldoras, del mismo estilo que las de Planes. Cada opción puede
 * llevar un número al lado (por ejemplo, cuántos programas hay).
 */
export function Pestanas<T extends string>({
  opciones,
  valor,
  alCambiar,
  etiqueta,
}: {
  opciones: { valor: T; texto: ReactNode; cuenta?: number }[]
  valor: T
  alCambiar: (valor: T) => void
  /** Nombre del grupo, para lectores de pantalla. */
  etiqueta: string
}) {
  return (
    <div
      className="grid gap-2"
      style={{ gridTemplateColumns: `repeat(${opciones.length}, minmax(0, 1fr))` }}
      role="tablist"
      aria-label={etiqueta}
    >
      {opciones.map((o) => {
        const activa = o.valor === valor
        return (
          <button
            key={o.valor}
            type="button"
            role="tab"
            aria-selected={activa}
            onClick={() => alCambiar(o.valor)}
            className={cn(
              'flex h-10 items-center justify-center gap-1.5 rounded-full border px-2 text-sm font-semibold',
              activa ? 'border-primary bg-primary text-primary-foreground' : 'text-muted-foreground',
            )}
          >
            {o.texto}
            {o.cuenta !== undefined && (
              <span
                className={cn(
                  'rounded-full px-1.5 text-xs',
                  activa ? 'bg-primary-foreground/20' : 'bg-muted text-foreground',
                )}
              >
                {o.cuenta}
              </span>
            )}
          </button>
        )
      })}
    </div>
  )
}
