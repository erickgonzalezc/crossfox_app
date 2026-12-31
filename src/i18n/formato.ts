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

/** "diciembre de 2026" para cualquier fecha de calendario "AAAA-MM-DD" de ese mes. */
export function formatearMes(fecha: string): string {
  const [a, m] = fecha.split('-').map(Number)
  return new Intl.DateTimeFormat(locale(), { month: 'long', year: 'numeric', timeZone: 'UTC' }).format(
    new Date(Date.UTC(a, m - 1, 1)),
  )
}

/** El primer día del mes, "AAAA-MM-01", movido n meses. */
export function sumarMeses(fecha: string, n: number): string {
  const [a, m] = fecha.split('-').map(Number)
  const d = new Date(Date.UTC(a, m - 1 + n, 1))
  return d.toISOString().slice(0, 10)
}

/** "lunes" para 1, "domingo" para 7 (dia_semana de las plantillas, F3-01). */
export function nombreDia(dia: number): string {
  // El 1 de enero de 2024 fue lunes.
  return new Intl.DateTimeFormat(locale(), { weekday: 'long', timeZone: 'UTC' }).format(
    new Date(Date.UTC(2024, 0, dia)),
  )
}

/** "6:00 a. m." para una hora del día "HH:MM" o "HH:MM:SS", ya en hora del gym. */
export function formatearHoraDelDia(hora: string): string {
  const [h, m] = hora.split(':').map(Number)
  return new Intl.DateTimeFormat(locale(), { hour: 'numeric', minute: '2-digit', timeZone: 'UTC' }).format(
    new Date(Date.UTC(2024, 0, 1, h, m)),
  )
}

/** La hora "HH:MM" en que termina una clase que empieza a `hora` y dura `minutos`. */
export function sumarMinutos(hora: string, minutos: number): string {
  const [h, m] = hora.split(':').map(Number)
  const total = (h * 60 + m + minutos) % (24 * 60)
  return `${String(Math.floor(total / 60)).padStart(2, '0')}:${String(total % 60).padStart(2, '0')}`
}

/** "AAAA-MM-DD" `n` días después (o antes, con `n` negativo) de `fecha`. */
export function sumarDias(fecha: string, n: number): string {
  const [a, m, d] = fecha.split('-').map(Number)
  return new Date(Date.UTC(a, m - 1, d + n)).toISOString().slice(0, 10)
}

/** 1 lunes … 7 domingo, para una fecha de calendario "AAAA-MM-DD". */
export function diaDeLaSemana(fecha: string): number {
  const [a, m, d] = fecha.split('-').map(Number)
  return new Date(Date.UTC(a, m - 1, d)).getUTCDay() || 7
}

/** La hora (0 a 23) de este momento en la hora del gym. */
export function horaActual(): number {
  return Number(
    new Intl.DateTimeFormat('en-US', { hour: 'numeric', hourCycle: 'h23', timeZone: ZONA_HORARIA }).format(new Date()),
  )
}

/** { dia: "lun", numero: "28" } para los botones de un calendario semanal. */
export function partesDia(fecha: string): { dia: string; numero: string } {
  const [a, m, d] = fecha.split('-').map(Number)
  const dia = new Intl.DateTimeFormat(locale(), { weekday: 'short', timeZone: 'UTC' })
    .format(new Date(Date.UTC(a, m - 1, d)))
    .replace('.', '')
  return { dia, numero: String(d) }
}

/** "lunes, 28 de diciembre" para una fecha de calendario "AAAA-MM-DD". */
export function formatearDiaSemana(fecha: string): string {
  const [a, m, d] = fecha.split('-').map(Number)
  return new Intl.DateTimeFormat(locale(), { weekday: 'long', day: 'numeric', month: 'long', timeZone: 'UTC' }).format(
    new Date(Date.UTC(a, m - 1, d)),
  )
}
