import type es from '@/i18n/textos/es.json'

export type ErrorAuth = keyof typeof es.auth.errores

/** Largo mínimo de la contraseña; Supabase Auth exige lo mismo. */
export const CLAVE_MINIMA = 8

/** Traduce el código de error de Supabase Auth a una llave de texto (auth.errores.*). */
export function errorAuth(error: { code?: string; status?: number } | null | undefined): ErrorAuth {
  switch (error?.code) {
    case 'invalid_credentials':
      return 'credenciales'
    case 'email_not_confirmed':
      return 'sinConfirmar'
    case 'user_already_exists':
    case 'email_exists':
      return 'yaExiste'
    case 'weak_password':
      return 'claveDebil'
    case 'same_password':
      return 'mismaClave'
    // El correo de Supabase sin SMTP propio solo llega al equipo del proyecto.
    case 'email_address_not_authorized':
      return 'correoNoDisponible'
    // El registro por correo está apagado en Supabase Auth.
    case 'email_provider_disabled':
    case 'signup_disabled':
      return 'registroCerrado'
    case 'over_email_send_rate_limit':
    case 'over_request_rate_limit':
      return 'demasiados'
    default:
      return error?.status === 429 ? 'demasiados' : 'general'
  }
}
