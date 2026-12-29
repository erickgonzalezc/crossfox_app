import { useEffect, useState, type ReactNode } from 'react'

import { supabase } from '@/lib/supabase'
import { borrarTodo } from '@/wod/sin-senal'
import { SesionContext, type EstadoSesion } from './contexto-sesion'

/**
 * Sigue la sesión de Supabase Auth. Supabase la guarda en el navegador, así que
 * quien entró una vez sigue dentro al volver a abrir la app, hasta que cierre
 * sesión. También recibe la sesión de un enlace mágico o de confirmación.
 */
export function ProveedorSesion({ children }: { children: ReactNode }) {
  const [estado, setEstado] = useState<EstadoSesion>({ estado: 'cargando' })

  useEffect(() => {
    const { data } = supabase.auth.onAuthStateChange((evento, sesion) => {
      // F4-08: al cerrar sesión no queda en el celular nada de lo guardado.
      if (evento === 'SIGNED_OUT') borrarTodo()
      setEstado(sesion ? { estado: 'con-sesion', sesion } : { estado: 'sin-sesion' })
    })
    return () => data.subscription.unsubscribe()
  }, [])

  return <SesionContext value={estado}>{children}</SesionContext>
}
