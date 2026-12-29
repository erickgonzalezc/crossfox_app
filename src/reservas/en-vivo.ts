import { useEffect, useState } from 'react'

import { supabase } from '@/lib/supabase'

/**
 * F3-08: cupos en vivo. La base avisa por el canal privado del gym
 * ("cupos:<gym_id>") cuando cambian los lugares de una sesión: solo el id,
 * nunca quién reservó. Devuelve un número que sube con cada aviso; quien lo
 * use lo pone en las dependencias de su carga para volver a pedir los datos.
 *
 * También sube al reconectarse y al volver a la pestaña, por si un aviso se
 * perdió mientras el celular dormía. Los avisos seguidos se juntan (400 ms).
 */
export function useAvisosCupos(gymId: string): number {
  const [avisos, setAvisos] = useState(0)

  useEffect(() => {
    let vivo = true
    let espera: ReturnType<typeof setTimeout> | undefined
    let conectado = false
    const avisar = () => {
      clearTimeout(espera)
      espera = setTimeout(() => setAvisos((n) => n + 1), 400)
    }
    const canal = supabase
      .channel(`cupos:${gymId}`, { config: { private: true } })
      .on('broadcast', { event: 'cupos' }, avisar)
    supabase.realtime.setAuth().then(() => {
      if (!vivo) return
      canal.subscribe((estado) => {
        if (estado !== 'SUBSCRIBED') return
        // La primera vez ya se cargó; después, es una reconexión.
        if (conectado) avisar()
        conectado = true
      })
    })
    const alVolver = () => {
      if (document.visibilityState === 'visible') avisar()
    }
    document.addEventListener('visibilitychange', alVolver)
    return () => {
      vivo = false
      clearTimeout(espera)
      document.removeEventListener('visibilitychange', alVolver)
      supabase.removeChannel(canal)
    }
  }, [gymId])

  return avisos
}
