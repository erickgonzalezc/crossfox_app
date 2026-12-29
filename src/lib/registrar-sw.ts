/**
 * F4-08: registra el service worker (public/sw.js) para abrir la app sin
 * señal. Solo en producción: en desarrollo, Vite sirve los archivos de otra
 * forma y un caché estorbaría.
 */
export function registrarServiceWorker() {
  if (!import.meta.env.PROD || !('serviceWorker' in navigator)) return
  window.addEventListener('load', () => {
    navigator.serviceWorker
      .register('/sw.js')
      .then(() => navigator.serviceWorker.ready)
      .then((registro) => {
        // Lo que esta primera visita ya cargó (fuentes, CSS), para guardarlo.
        const urls = performance.getEntriesByType('resource').map((e) => e.name)
        registro.active?.postMessage({ tipo: 'guardar', urls })
      })
      .catch(() => {
        // Sin service worker la app funciona igual, solo que no sin señal.
      })
  })
}
