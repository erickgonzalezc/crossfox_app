import { supabase } from '@/lib/supabase'

const BUCKET = 'fotos-perfil'
const LADO = 512 // px: suficiente para un avatar nítido y pesa ~50 KB
const VIGENCIA_URL = 60 * 60 // segundos

/**
 * Recorta la foto al centro en un cuadrado de 512 px y la pasa a JPEG. Así
 * una foto de 5 MB del celular sube en unos 50 KB, muy por debajo del límite
 * de 1 MB del bucket.
 */
export async function prepararFoto(archivo: File): Promise<Blob> {
  const imagen = await createImageBitmap(archivo)
  const lado = Math.min(imagen.width, imagen.height)
  const lienzo = document.createElement('canvas')
  lienzo.width = LADO
  lienzo.height = LADO
  const contexto = lienzo.getContext('2d')
  if (!contexto) throw new Error('Sin canvas 2D')
  contexto.drawImage(imagen, (imagen.width - lado) / 2, (imagen.height - lado) / 2, lado, lado, 0, 0, LADO, LADO)
  imagen.close()

  return new Promise((resolver, rechazar) =>
    lienzo.toBlob((blob) => (blob ? resolver(blob) : rechazar(new Error('No se pudo convertir la foto'))), 'image/jpeg', 0.85),
  )
}

/**
 * Sube la foto a {gym_id}/{miembro_id}/ con un nombre nuevo cada vez (así el
 * navegador nunca muestra la anterior desde su caché) y devuelve la ruta.
 */
export async function subirFoto(gymId: string, miembroId: string, foto: Blob): Promise<string> {
  const ruta = `${gymId}/${miembroId}/${crypto.randomUUID()}.jpg`
  const { error } = await supabase.storage.from(BUCKET).upload(ruta, foto, { contentType: 'image/jpeg' })
  if (error) throw error
  return ruta
}

/** URL firmada para mostrar la foto; vence en una hora. */
export async function urlFoto(ruta: string): Promise<string | null> {
  const { data } = await supabase.storage.from(BUCKET).createSignedUrl(ruta, VIGENCIA_URL)
  return data?.signedUrl ?? null
}

export async function borrarFoto(ruta: string): Promise<void> {
  await supabase.storage.from(BUCKET).remove([ruta])
}

/**
 * URLs firmadas ya pedidas, mientras les quede vida. Así, cuando el calendario
 * se recarga en vivo (F3-08), las fotos no se vuelven a descargar ni parpadean.
 */
const cache = new Map<string, { url: string; vence: number }>()
const MARGEN_MS = 5 * 60 * 1000

/** URLs firmadas de varias fotos en una sola llamada (las de los inscritos de la semana). */
export async function urlsFotos(rutas: string[]): Promise<Map<string, string>> {
  const ahora = Date.now()
  const resultado = new Map<string, string>()
  const faltan: string[] = []
  for (const ruta of rutas) {
    const guardada = cache.get(ruta)
    if (guardada && guardada.vence > ahora + MARGEN_MS) resultado.set(ruta, guardada.url)
    else faltan.push(ruta)
  }
  if (faltan.length > 0) {
    const { data } = await supabase.storage.from(BUCKET).createSignedUrls(faltan, VIGENCIA_URL)
    for (const x of data ?? []) {
      if (!x.path || !x.signedUrl) continue
      cache.set(x.path, { url: x.signedUrl, vence: ahora + VIGENCIA_URL * 1000 })
      resultado.set(x.path, x.signedUrl)
    }
  }
  return resultado
}
