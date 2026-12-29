// F0-14: el gym va en la primera parte de la URL (/{slug}/...).
// Estas reglas se repetirán como restricción en gyms.slug (F1-02),
// para que la base y la app acepten exactamente los mismos slugs.

/** Minúsculas, números y guiones; sin guion al inicio, al final ni dos seguidos. 3 a 40 caracteres. */
const FORMATO_SLUG = /^[a-z0-9]+(?:-[a-z0-9]+)*$/

/**
 * Palabras que no pueden ser el slug de un gym, porque son o serán rutas
 * de la app o archivos del sitio (por ejemplo /assets/... del build de Vite).
 */
export const SLUGS_RESERVADOS = new Set([
  'admin',
  'api',
  'app',
  'assets',
  'auth',
  'ayuda',
  'cuenta',
  'entrar',
  'favicon',
  'gym',
  'gyms',
  'icons',
  'iconos',
  'legal',
  'manifest',
  'privacidad',
  'registro',
  'salir',
  'soporte',
  'static',
  'terminos',
])

export function esSlugValido(slug: string | undefined): slug is string {
  return (
    slug !== undefined &&
    slug.length >= 3 &&
    slug.length <= 40 &&
    FORMATO_SLUG.test(slug) &&
    !SLUGS_RESERVADOS.has(slug)
  )
}
