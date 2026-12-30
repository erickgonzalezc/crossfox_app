import { Hoy } from './hoy'

/**
 * /{gym}/admin: solo las clases del día (Hoy). Pagos por revisar, solicitudes
 * de datos y el enlace de registro viven en Gestión (F6-13). El resumen del
 * gym llega en F6-01.
 */
export function PanelAdmin() {
  return <Hoy />
}
