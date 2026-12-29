import { supabase } from '@/lib/supabase'

const BUCKET = 'comprobantes'
const LADO_MAXIMO = 1600 // px: se lee bien el número de una transferencia y pesa unos cientos de KB
const VIGENCIA_URL = 60 * 5 // segundos

/**
 * F2-06: reduce la foto del comprobante a 1600 px por el lado más largo y la
 * pasa a JPEG, en el navegador. Una captura o una foto de 5 MB del celular
 * sube en unos cientos de KB, por debajo del límite de 2 MB del bucket.
 */
export async function prepararComprobante(archivo: File): Promise<Blob> {
  const imagen = await createImageBitmap(archivo)
  const escala = Math.min(1, LADO_MAXIMO / Math.max(imagen.width, imagen.height))
  const lienzo = document.createElement('canvas')
  lienzo.width = Math.round(imagen.width * escala)
  lienzo.height = Math.round(imagen.height * escala)
  const contexto = lienzo.getContext('2d')
  if (!contexto) throw new Error('Sin canvas 2D')
  contexto.fillStyle = '#ffffff' // un PNG con transparencia no queda negro
  contexto.fillRect(0, 0, lienzo.width, lienzo.height)
  contexto.drawImage(imagen, 0, 0, lienzo.width, lienzo.height)
  imagen.close()

  return new Promise((resolver, rechazar) =>
    lienzo.toBlob(
      (blob) => (blob ? resolver(blob) : rechazar(new Error('No se pudo convertir el comprobante'))),
      'image/jpeg',
      0.82,
    ),
  )
}

/** Sube el comprobante a {gym_id}/{miembro_id}/ (F2-15) y devuelve la ruta. */
export async function subirComprobante(gymId: string, miembroId: string, archivo: Blob): Promise<string> {
  const ruta = `${gymId}/${miembroId}/${crypto.randomUUID()}.jpg`
  const { error } = await supabase.storage.from(BUCKET).upload(ruta, archivo, { contentType: 'image/jpeg' })
  if (error) throw error
  return ruta
}

/** URL firmada para ver un comprobante; vence en 5 minutos. El bucket no es público. */
export async function urlComprobante(ruta: string): Promise<string | null> {
  const { data } = await supabase.storage.from(BUCKET).createSignedUrl(ruta, VIGENCIA_URL)
  return data?.signedUrl ?? null
}
