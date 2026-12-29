// Fechas, horas y dinero según el idioma elegido, siempre en hora del gym.
// En F1-02 la zona y la moneda vendrán de la configuración del gym.
import i18n from './index'

const ZONA_HORARIA = 'America/Costa_Rica'
const MONEDA = 'CRC' as const

const locale = () => (i18n.resolvedLanguage === 'en' ? 'en-US' : 'es-CR')

/** "lunes, 28 de diciembre" */
export function formatearFecha(fecha: Date): string {
  return new Intl.DateTimeFormat(locale(), {
    weekday: 'long',
    day: 'numeric',
    month: 'long',
    timeZone: ZONA_HORARIA,
  }).format(fecha)
}

/** "6:00 a. m." */
export function formatearHora(fecha: Date): string {
  return new Intl.DateTimeFormat(locale(), {
    hour: 'numeric',
    minute: '2-digit',
    timeZone: ZONA_HORARIA,
  }).format(fecha)
}

/** "₡25 000" en español, "₡25,000" en inglés; "$45,50" o "$45.50" en dólares. */
export function formatearMonto(monto: number, moneda: 'CRC' | 'USD' = MONEDA): string {
  return new Intl.NumberFormat(locale(), {
    style: 'currency',
    currency: moneda,
    currencyDisplay: 'narrowSymbol', // ₡ también en inglés, no "CRC"
    maximumFractionDigits: moneda === 'CRC' ? 0 : 2,
  }).format(monto)
}

/** Hoy en la hora del gym, como fecha de calendario "AAAA-MM-DD". */
export function fechaHoy(): string {
  return new Intl.DateTimeFormat('en-CA', { timeZone: ZONA_HORARIA }).format(new Date())
}

/** Suma días a una fecha de calendario "AAAA-MM-DD". */
export function sumarDias(fecha: string, dias: number): string {
  const [a, m, d] = fecha.split('-').map(Number)
  return new Date(Date.UTC(a, m - 1, d + dias)).toISOString().slice(0, 10)
}

/** "28 de enero de 2027" para una fecha de calendario "AAAA-MM-DD". */
export function formatearDia(fecha: string): string {
  const [a, m, d] = fecha.split('-').map(Number)
  return new Intl.DateTimeFormat(locale(), {
    day: 'numeric',
    month: 'long',
    year: 'numeric',
    timeZone: 'UTC', // la fecha ya es del gym: no se convierte
  }).format(new Date(Date.UTC(a, m - 1, d)))
}
