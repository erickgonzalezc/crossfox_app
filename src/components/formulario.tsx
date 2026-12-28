import type { ComponentProps, InputHTMLAttributes, ReactNode, TextareaHTMLAttributes } from 'react'

import { Button } from '@/components/ui/button'
import { cn } from '@/lib/utils'

/** Campo con su etiqueta, en el estilo del diseño (44 px de alto, fondo oscuro). */
export function Campo({
  etiqueta,
  ayuda,
  className,
  ...props
}: InputHTMLAttributes<HTMLInputElement> & { etiqueta: string; ayuda?: string }) {
  return (
    <label className="flex flex-col gap-1.5 text-sm font-semibold">
      {etiqueta}
      <input
        className={cn(
          'h-11 rounded-[10px] border bg-background px-3 text-[15px] font-normal text-foreground outline-none placeholder:text-muted-foreground focus-visible:border-ring focus-visible:ring-3 focus-visible:ring-ring/40',
          className,
        )}
        {...props}
      />
      {ayuda && <span className="text-xs font-normal text-muted-foreground">{ayuda}</span>}
    </label>
  )
}

/** Texto de varias líneas con su etiqueta y, si tiene límite, el conteo de caracteres. */
export function AreaTexto({
  etiqueta,
  ayuda,
  className,
  ...props
}: TextareaHTMLAttributes<HTMLTextAreaElement> & { etiqueta: string; ayuda?: string }) {
  const largo = typeof props.value === 'string' ? props.value.length : 0
  return (
    <label className="flex flex-col gap-1.5 text-sm font-semibold">
      {etiqueta}
      <textarea
        rows={3}
        className={cn(
          'min-h-20 rounded-[10px] border bg-background px-3 py-2.5 text-[15px] font-normal text-foreground outline-none placeholder:text-muted-foreground focus-visible:border-ring focus-visible:ring-3 focus-visible:ring-ring/40',
          className,
        )}
        {...props}
      />
      {(ayuda || props.maxLength) && (
        <span className="flex justify-between gap-3 text-xs font-normal text-muted-foreground">
          <span>{ayuda}</span>
          {props.maxLength && (
            <span aria-hidden>
              {largo}/{props.maxLength}
            </span>
          )}
        </span>
      )}
    </label>
  )
}

/** Botón principal de pantalla completa (52 px, color del gym). */
export function BotonPrincipal({
  children,
  ocupado,
  textoOcupado,
  ...props
}: Omit<ComponentProps<typeof Button>, 'className'> & {
  children: ReactNode
  ocupado?: boolean
  textoOcupado?: string
}) {
  return (
    <Button
      className="h-13 w-full rounded-[14px] text-[15px] font-bold"
      disabled={ocupado || props.disabled}
      aria-busy={ocupado}
      {...props}
    >
      {ocupado && textoOcupado ? textoOcupado : children}
    </Button>
  )
}

/** Mensaje bajo un formulario: error (rojo) o confirmación (verde). Se anuncia a lectores de pantalla. */
export function Aviso({ tipo, children }: { tipo: 'error' | 'ok'; children: ReactNode }) {
  return (
    <p
      role={tipo === 'error' ? 'alert' : 'status'}
      className={cn(
        'rounded-xl border px-3 py-2.5 text-sm',
        tipo === 'error' ? 'border-destructive text-destructive' : 'border-exito text-exito',
      )}
    >
      {children}
    </p>
  )
}

/** Marco de las pantallas de acceso: nombre del gym arriba y el contenido en una tarjeta. */
export function PantallaAcceso({ gym, titulo, children }: { gym: string; titulo: string; children: ReactNode }) {
  return (
    <main className="mx-auto flex min-h-svh w-full max-w-md flex-col justify-center gap-6 px-5 py-10">
      <div className="flex items-center gap-2.5">
        <span aria-hidden className="size-10 shrink-0 rounded-[10px] bg-elevada" />
        <span className="titulo truncate text-2xl tracking-wide">{gym}</span>
      </div>
      <h1 className="titulo text-[34px]">{titulo}</h1>
      <div className="flex flex-col gap-4 rounded-2xl border bg-card p-5">{children}</div>
    </main>
  )
}
