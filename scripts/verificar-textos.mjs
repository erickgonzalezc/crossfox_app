// F0-13: verifica que todos los idiomas tengan exactamente las mismas llaves
// de texto que el español. Corre en CI con npm run textos:verificar.
import { readdirSync, readFileSync } from 'node:fs'
import { join } from 'node:path'

const carpeta = join(import.meta.dirname, '..', 'src', 'i18n', 'textos')

function llaves(objeto, prefijo = '') {
  return Object.entries(objeto).flatMap(([llave, valor]) =>
    typeof valor === 'object' && valor !== null
      ? llaves(valor, `${prefijo}${llave}.`)
      : [`${prefijo}${llave}`],
  )
}

const leer = (archivo) => JSON.parse(readFileSync(join(carpeta, archivo), 'utf8'))
const base = new Set(llaves(leer('es.json')))
let errores = 0

for (const archivo of readdirSync(carpeta).filter((f) => f.endsWith('.json') && f !== 'es.json')) {
  const otras = new Set(llaves(leer(archivo)))
  for (const llave of base) {
    if (!otras.has(llave)) {
      console.error(`${archivo}: falta "${llave}"`)
      errores++
    }
  }
  for (const llave of otras) {
    if (!base.has(llave)) {
      console.error(`${archivo}: sobra "${llave}" (no existe en es.json)`)
      errores++
    }
  }
}

if (errores > 0) {
  process.exit(1)
}
console.log(`Textos completos: ${base.size} llaves en cada idioma.`)
