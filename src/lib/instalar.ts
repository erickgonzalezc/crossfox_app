import { useSyncExternalStore } from 'react'

/**
 * F0-09: instalar la app en el celular. Chrome y Edge (Android y escritorio)
 * avisan con `beforeinstallprompt` que la app se puede instalar; se guarda ese
 * evento para abrir el diálogo cuando el atleta toque "Instalar". Safari en
 * iPhone no lo tiene: ahí solo se explica cómo agregarla a la pantalla de inicio.
 */

type EventoInstalar = Event & {
  prompt: () => Promise<void>
  userChoice: Promise<{ outcome: 'accepted' | 'dismissed' }>
}

/** instalada: ya se abrió como app · disponible: el navegador ofrece instalarla · ios: a mano en Safari · no: nada que ofrecer. */
export type EstadoInstalacion = 'instalada' | 'disponible' | 'ios' | 'no'

let evento: EventoInstalar | null = null
let recienInstalada = false
const oyentes = new Set<() => void>()
const avisar = () => oyentes.forEach((o) => o())

const comoApp = () =>
  window.matchMedia('(display-mode: standalone)').matches ||
  (navigator as Navigator & { standalone?: boolean }).standalone === true

const esIos = () => /iphone|ipad|ipod/i.test(navigator.userAgent)

function estado(): EstadoInstalacion {
  if (recienInstalada || comoApp()) return 'instalada'
  if (evento) return 'disponible'
  return esIos() ? 'ios' : 'no'
}

/** Se llama una vez al arrancar: el aviso del navegador puede llegar antes de abrir el perfil. */
export function escucharInstalacion() {
  window.addEventListener('beforeinstallprompt', (e) => {
    e.preventDefault() // sin la barra automática: se ofrece desde el perfil
    evento = e as EventoInstalar
    avisar()
  })
  window.addEventListener('appinstalled', () => {
    evento = null
    recienInstalada = true
    avisar()
  })
}

export function useInstalacion(): EstadoInstalacion {
  return useSyncExternalStore(
    (oyente) => {
      oyentes.add(oyente)
      return () => oyentes.delete(oyente)
    },
    estado,
  )
}

/** Abre el diálogo de instalación del navegador. */
export async function instalar() {
  if (!evento) return
  await evento.prompt()
  await evento.userChoice
  evento = null // el navegador no deja usar el mismo aviso dos veces
  avisar()
}
