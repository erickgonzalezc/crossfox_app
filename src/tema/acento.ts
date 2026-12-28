// F0-08: color de acento de cada gym (docs/diseno.md, "Personalización por gym").
// El acento se usa como fondo de botones con texto oscuro encima y como color
// de texto sobre las tarjetas, así que debe leerse bien en los dos casos.

/** Los cuatro acentos propuestos en el diseño. Un gym también puede usar el color de su marca. */
export const ACENTOS = {
  lima: '#C6F432',
  naranja: '#FF7A45',
  azul: '#5AB0FF',
  rosa: '#FF5C93',
} as const

export const ACENTO_POR_DEFECTO = ACENTOS.lima

/** La superficie más clara sobre la que aparece el acento como texto (tarjetas, barras). */
const SUPERFICIE = '#15181D'

/** Contraste mínimo de texto normal según WCAG AA. */
export const CONTRASTE_MINIMO = 4.5

const FORMATO_HEX = /^#?([0-9a-f]{3}|[0-9a-f]{6})$/i

/** "#abc", "abc" o "#AABBCC" → "#AABBCC". Devuelve null si no es un color hex válido. */
export function normalizarHex(color: string): string | null {
  const coincidencia = FORMATO_HEX.exec(color.trim())
  if (!coincidencia) {
    return null
  }
  let hex = coincidencia[1]
  if (hex.length === 3) {
    hex = [...hex].map((c) => c + c).join('')
  }
  return `#${hex.toUpperCase()}`
}

function canales(hex: string): [number, number, number] {
  const n = Number.parseInt(hex.slice(1), 16)
  return [(n >> 16) & 255, (n >> 8) & 255, n & 255]
}

/** Luminancia relativa de WCAG 2. */
function luminancia(hex: string): number {
  const [r, g, b] = canales(hex).map((c) => {
    const s = c / 255
    return s <= 0.04045 ? s / 12.92 : ((s + 0.055) / 1.055) ** 2.4
  })
  return 0.2126 * r + 0.7152 * g + 0.0722 * b
}

/** Contraste entre dos colores hex normalizados, de 1 a 21. */
export function contraste(a: string, b: string): number {
  const [claro, oscuro] = [luminancia(a), luminancia(b)].sort((x, y) => y - x)
  return (claro + 0.05) / (oscuro + 0.05)
}

/**
 * ¿Se lee bien este acento? Basta con medirlo contra la superficie de las
 * tarjetas: el fondo y el texto sobre el acento son más oscuros todavía,
 * así que ahí el contraste siempre es mayor.
 */
export function esAcentoLegible(color: string): boolean {
  const hex = normalizarHex(color)
  return hex !== null && contraste(hex, SUPERFICIE) >= CONTRASTE_MINIMO
}

/** Mezcla el color con blanco en la proporción dada (0 = igual, 1 = blanco). */
function aclarar(hex: string, proporcion: number): string {
  const mezcla = canales(hex).map((c) => Math.round(c + (255 - c) * proporcion))
  return `#${mezcla.map((c) => c.toString(16).padStart(2, '0')).join('').toUpperCase()}`
}

/**
 * El acento listo para usar: el mismo color si se lee bien o, si no, el tono
 * más cercano que sí se lee, aclarándolo de a poco. Un valor que no es un
 * color devuelve el acento por defecto.
 */
export function acentoLegible(color: string): string {
  const hex = normalizarHex(color)
  if (hex === null) {
    return ACENTO_POR_DEFECTO
  }
  for (let paso = 0; paso <= 20; paso++) {
    const candidato = aclarar(hex, paso / 20)
    if (contraste(candidato, SUPERFICIE) >= CONTRASTE_MINIMO) {
      return candidato
    }
  }
  return ACENTO_POR_DEFECTO
}

/** Pone el acento del gym en toda la app (la variable --acento de src/index.css). */
export function aplicarAcento(color: string | null | undefined): void {
  document.documentElement.style.setProperty('--acento', acentoLegible(color ?? ACENTO_POR_DEFECTO))
}
