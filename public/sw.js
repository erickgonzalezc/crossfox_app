// F4-08: service worker de la app, para abrirla sin señal.
//
// Solo guarda la app (el HTML y los archivos de /assets), nunca las respuestas
// de Supabase: los datos que se ven sin señal (el WOD del día) los guarda la
// propia app en el celular y los borra al cerrar sesión.
//
// - Páginas: primero la red; sin señal, el index.html guardado (la app es una
//   SPA: cualquier ruta abre el mismo HTML).
// - /assets/*: llevan un hash en el nombre y no cambian; se sirven del caché y,
//   si no están, se piden y se guardan.
// - Lo demás de este mismo sitio (iconos): primero la red, si no, el caché.
// - Otros sitios (Supabase, fuentes externas): no se tocan.

const CACHE = 'crossfit-app-v1'
const INDICE = '/index.html'

/** Los archivos de /assets que pide un index.html. */
const assetsDe = (html) => [...html.matchAll(/(?:src|href)="(\/assets\/[^"]+)"/g)].map((m) => m[1])

async function guardarIndice(respuesta) {
  const cache = await caches.open(CACHE)
  const html = await respuesta.clone().text()
  await cache.put(INDICE, respuesta)
  const vigentes = new Set(assetsDe(html))
  // Al publicar una versión nueva, el JS y el CSS viejos ya no se usan.
  for (const pedido of await cache.keys()) {
    const ruta = new URL(pedido.url).pathname
    if (ruta.startsWith('/assets/') && /\.(js|css)$/.test(ruta) && !vigentes.has(ruta)) await cache.delete(pedido)
  }
  await Promise.all([...vigentes].map((ruta) => cache.match(ruta).then((r) => r || cache.add(ruta).catch(() => {}))))
}

self.addEventListener('install', (evento) => {
  evento.waitUntil(
    fetch('/', { cache: 'no-cache' })
      .then((r) => (r.ok ? guardarIndice(r) : undefined))
      .catch(() => {})
      .then(() => self.skipWaiting()),
  )
})

self.addEventListener('activate', (evento) => {
  evento.waitUntil(
    caches
      .keys()
      .then((nombres) => Promise.all(nombres.filter((n) => n !== CACHE).map((n) => caches.delete(n))))
      .then(() => self.clients.claim()),
  )
})

self.addEventListener('fetch', (evento) => {
  const { request } = evento
  if (request.method !== 'GET') return
  const url = new URL(request.url)
  if (url.origin !== self.location.origin) return

  if (request.mode === 'navigate') {
    evento.respondWith(
      fetch(request)
        .then((r) => {
          if (r.ok && (r.headers.get('content-type') || '').includes('text/html')) {
            evento.waitUntil(guardarIndice(r.clone()))
          }
          return r
        })
        .catch(() => caches.match(INDICE).then((r) => r || Response.error())),
    )
    return
  }

  if (url.pathname.startsWith('/assets/')) {
    evento.respondWith(
      caches.match(request).then(
        (guardada) =>
          guardada ||
          fetch(request).then((r) => {
            if (r.ok) {
              const copia = r.clone()
              evento.waitUntil(caches.open(CACHE).then((c) => c.put(request, copia)))
            }
            return r
          }),
      ),
    )
    return
  }

  evento.respondWith(
    fetch(request)
      .then((r) => {
        if (r.ok) {
          const copia = r.clone()
          evento.waitUntil(caches.open(CACHE).then((c) => c.put(request, copia)))
        }
        return r
      })
      .catch(() => caches.match(request).then((r) => r || Response.error())),
  )
})

// La primera visita carga la app antes de que exista el service worker: la
// página le manda lo que ya cargó (fuentes, imágenes) para guardarlo también.
self.addEventListener('message', (evento) => {
  if (evento.data?.tipo !== 'guardar' || !Array.isArray(evento.data.urls)) return
  const propias = evento.data.urls.filter((u) => {
    try {
      const url = new URL(u)
      return url.origin === self.location.origin && url.pathname.startsWith('/assets/')
    } catch {
      return false
    }
  })
  evento.waitUntil(
    caches.open(CACHE).then((c) => Promise.all(propias.map((u) => c.match(u).then((r) => r || c.add(u).catch(() => {}))))),
  )
})
