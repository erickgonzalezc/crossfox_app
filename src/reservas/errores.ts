import type { TFunction } from 'i18next'

import type es from '@/i18n/textos/es.json'

/** Los códigos que reservar_clase(), unirse_lista_espera() y cancelar_reserva() mandan en el hint. */
type CodigoError = keyof typeof es.reservas.errores
const CODIGOS = new Set<string>([
  'cuenta_no_activa',
  'perfil_incompleto',
  'sesion_cancelada',
  'cerrada',
  'fuera_de_ventana',
  'sin_plan',
  'congelada',
  'tipo_no_permitido',
  'limite_semanal',
  'sin_clases',
  'penalizado',
  'ya_reservo_dia',
  'ya_reservada',
  'llena',
  'no_cancelable',
  'hay_cupo',
] satisfies CodigoError[])

/** El mensaje para el atleta (o para quien reserva a su nombre) de un error de regla. */
export function explicarError(t: TFunction, hint: string | undefined, corte: number): string {
  return t(hint && CODIGOS.has(hint) ? `reservas.errores.${hint as CodigoError}` : 'reservas.errores.generico', {
    minutos: corte,
  })
}
