import { useEffect, useState } from 'react'

import { supabase } from '@/lib/supabase'
import { useMembresia } from '@/sesion/contexto-membresia'

export type MembresiaFila = {
  id: string
  miembro_id: string
  plan_nombre: string
  inicio: string
  fin: string
}

export type PlanActivo = {
  id: string
  nombre: string
  precio: number
  moneda: 'CRC' | 'USD'
  vigencia_dias: number
}

/**
 * Las membresías vigentes y los planes activos del gym, para la lista de
 * Equipo (F2-04). Se cargan una vez para todos los miembros.
 */
export function useMembresiasDelGym(recargas: number) {
  const { gymId } = useMembresia()
  const [datos, setDatos] = useState<{ membresias: MembresiaFila[]; planes: PlanActivo[] }>({
    membresias: [],
    planes: [],
  })

  useEffect(() => {
    let vigente = true
    Promise.all([
      supabase
        .from('membresias')
        .select('id, miembro_id, plan_nombre, inicio, fin')
        .eq('gym_id', gymId)
        .eq('estado', 'vigente')
        .order('inicio'),
      supabase
        .from('planes')
        .select('id, nombre, precio, moneda, vigencia_dias')
        .eq('gym_id', gymId)
        .eq('activo', true)
        .order('nombre'),
    ]).then(([m, p]) => {
      if (!vigente) return
      setDatos({
        membresias: m.data ?? [],
        planes: (p.data ?? []).map((plan) => ({ ...plan, moneda: plan.moneda as PlanActivo['moneda'] })),
      })
    })
    return () => {
      vigente = false
    }
  }, [gymId, recargas])

  return datos
}
