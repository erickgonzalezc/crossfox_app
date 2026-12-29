import { esSlugValido } from './slug'

// F0-09: la app instalada abre en "/" (start_url del manifest). Para que abra
// en el gym del atleta, se recuerda el último gym que abrió en este celular.
// Es solo el slug, que va en la URL: no es un dato personal.

const CLAVE = 'ultimo-gym'

export function recordarGym(slug: string) {
  try {
    localStorage.setItem(CLAVE, slug)
  } catch {
    // Sin localStorage, "/" muestra la pantalla de siempre.
  }
}

export function ultimoGym(): string | null {
  try {
    const slug = localStorage.getItem(CLAVE)
    return esSlugValido(slug ?? undefined) ? slug : null
  } catch {
    return null
  }
}
