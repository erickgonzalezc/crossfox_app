import { ArrowDown, ArrowUp, Plus, X } from 'lucide-react'
import { useId, useState, type KeyboardEvent } from 'react'
import { useTranslation } from 'react-i18next'

import { Button } from '@/components/ui/button'

import type { Movimiento } from './wod'

/** Un movimiento elegido en el formulario, antes de guardarse. */
export type Elegido = { clave: string; movimiento_id: string; nombre: string; prescripcion: string }

const normalizar = (texto: string) => texto.trim().toLowerCase()

/**
 * F4-06: los movimientos de una parte del WOD, escogidos del catálogo. Se
 * busca por nombre; si no está, el staff lo agrega al catálogo desde aquí.
 * Cada uno lleva su prescripción ("5x5 al 75%", "21-15-9") y se reordena.
 */
export function ElegirMovimientos({
  etiqueta,
  catalogo,
  elegidos,
  alCambiar,
  alCrear,
}: {
  etiqueta: string
  catalogo: Movimiento[]
  elegidos: Elegido[]
  alCambiar: (elegidos: Elegido[]) => void
  /** Agrega un movimiento nuevo al catálogo; null si no se pudo. */
  alCrear: (nombre: string) => Promise<Movimiento | null>
}) {
  const { t } = useTranslation()
  const lista = useId()
  const [busqueda, setBusqueda] = useState('')
  const [creando, setCreando] = useState(false)
  const [error, setError] = useState(false)

  const activos = catalogo.filter((m) => m.activo)
  const exacto = catalogo.find((m) => normalizar(m.nombre) === normalizar(busqueda))

  const agregar = (m: Movimiento) => {
    alCambiar([...elegidos, { clave: crypto.randomUUID(), movimiento_id: m.id, nombre: m.nombre, prescripcion: '' }])
    setBusqueda('')
    setError(false)
  }

  const escribir = (valor: string) => {
    setBusqueda(valor)
    // Al elegir una opción de la lista, el valor es el nombre exacto.
    const m = activos.find((x) => x.nombre === valor)
    if (m) agregar(m)
  }

  const crear = async () => {
    const nombre = busqueda.trim()
    if (!nombre) return
    if (exacto) return agregar(exacto)
    setCreando(true)
    const nuevo = await alCrear(nombre)
    setCreando(false)
    if (nuevo) agregar(nuevo)
    else setError(true)
  }

  const alTeclear = (e: KeyboardEvent<HTMLInputElement>) => {
    if (e.key !== 'Enter') return
    e.preventDefault() // no envía el formulario del WOD
    void crear()
  }

  const mover = (i: number, paso: -1 | 1) => {
    const copia = [...elegidos]
    const [m] = copia.splice(i, 1)
    copia.splice(i + paso, 0, m)
    alCambiar(copia)
  }

  return (
    <div className="flex flex-col gap-2 rounded-xl bg-muted/40 p-3">
      <span className="text-xs font-bold tracking-wide text-muted-foreground uppercase">{etiqueta}</span>

      {elegidos.length > 0 && (
        <ol className="flex flex-col gap-2">
          {elegidos.map((m, i) => (
            <li key={m.clave} className="flex flex-wrap items-center gap-2">
              <span className="min-w-28 text-sm font-semibold">{m.nombre}</span>
              <input
                aria-label={t('editorWod.prescripcionDe', { nombre: m.nombre })}
                placeholder={t('editorWod.prescripcionEjemplo')}
                maxLength={200}
                value={m.prescripcion}
                onChange={(e) =>
                  alCambiar(elegidos.map((x) => (x.clave === m.clave ? { ...x, prescripcion: e.target.value } : x)))
                }
                className="h-9 min-w-0 flex-1 rounded-lg border bg-background px-2 text-sm"
              />
              <span className="flex">
                <Button
                  type="button"
                  variant="ghost"
                  className="size-9 p-0"
                  disabled={i === 0}
                  aria-label={t('editorWod.subir', { nombre: m.nombre })}
                  onClick={() => mover(i, -1)}
                >
                  <ArrowUp aria-hidden />
                </Button>
                <Button
                  type="button"
                  variant="ghost"
                  className="size-9 p-0"
                  disabled={i === elegidos.length - 1}
                  aria-label={t('editorWod.bajar', { nombre: m.nombre })}
                  onClick={() => mover(i, 1)}
                >
                  <ArrowDown aria-hidden />
                </Button>
                <Button
                  type="button"
                  variant="ghost"
                  className="size-9 p-0"
                  aria-label={t('editorWod.quitar', { nombre: m.nombre })}
                  onClick={() => alCambiar(elegidos.filter((x) => x.clave !== m.clave))}
                >
                  <X aria-hidden />
                </Button>
              </span>
            </li>
          ))}
        </ol>
      )}

      <div className="flex gap-2">
        <input
          list={lista}
          aria-label={t('editorWod.buscarMovimiento', { parte: etiqueta })}
          placeholder={t('editorWod.buscarMovimientoEjemplo')}
          value={busqueda}
          onChange={(e) => escribir(e.target.value)}
          onKeyDown={alTeclear}
          className="h-10 min-w-0 flex-1 rounded-lg border bg-background px-3 text-sm"
        />
        <datalist id={lista}>
          {activos.map((m) => (
            <option key={m.id} value={m.nombre} />
          ))}
        </datalist>
        {busqueda.trim() && (
          <Button type="button" variant="outline" className="h-10 rounded-lg" disabled={creando} onClick={() => void crear()}>
            <Plus aria-hidden />
            {exacto ? t('editorWod.agregarMovimiento') : t('editorWod.crearMovimiento', { nombre: busqueda.trim() })}
          </Button>
        )}
      </div>
      {error && <p className="text-xs text-destructive">{t('editorWod.errorMovimiento')}</p>}
    </div>
  )
}
