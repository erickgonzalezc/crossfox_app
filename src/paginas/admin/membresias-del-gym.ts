import { useEffect, useState } from 'react'

import { fechaHoy } from '@/i18n/formato'
import type { Database } from '@/lib/database.types'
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
}

/** Una fila de estado_membresias() (F2-08): activa, por vencer, congelada, vencida o sin plan. */
export type EstadoMembresia = Database['public']['Functions']['estado_membresias']['Returns'][number]

export type CongelamientoFila = {
  id: string
  membresia_id: string
  miembro_id: string
  inicio: string
  fin: string
  dias: number
  motivo: 'vacaciones' | 'lesion'
  nota: string
}

export type DatosMembresias = {
  membresias: MembresiaFila[]
  planes: PlanActivo[]
  estados: Record<string, EstadoMembresia>
  /** Congelamientos que no se han anulado y no han terminado. */
  congelamientos: CongelamientoFila[]
}

/**
 * Las membresías vigentes, su estado, los congelamientos y los planes activos
 * del gym, para la lista de Equipo (F2-04, F2-08, F2-12). Se cargan una vez
 * para todos los miembros.
 */
export function useMembresiasDelGym(recargas: number): DatosMembresias {
  const { gymId } = useMembresia()
  const [datos, setDatos] = useState<DatosMembresias>({ membresias: [], planes: [], estados: {}, congelamientos: [] })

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
        .select('id, nombre, precio, moneda')
        .eq('gym_id', gymId)
        .eq('activo', true)
        .order('nombre'),
      supabase.rpc('estado_membresias', { p_gym_id: gymId }),
      supabase
        .from('congelamientos')
        .select('id, membresia_id, miembro_id, inicio, fin, dias, motivo, nota')
        .eq('gym_id', gymId)
        .is('anulado_en', null)
        .gte('fin', fechaHoy())
        .order('inicio'),
    ]).then(([m, p, e, c]) => {
      if (!vigente) return
      setDatos({
        membresias: m.data ?? [],
        planes: (p.data ?? []).map((plan) => ({ ...plan, moneda: plan.moneda as PlanActivo['moneda'] })),
        estados: Object.fromEntries((e.data ?? []).map((fila) => [fila.miembro_id, fila])),
        congelamientos: (c.data ?? []).map((fila) => ({
          ...fila,
          fin: fila.fin ?? fila.inicio,
          motivo: fila.motivo as CongelamientoFila['motivo'],
        })),
      })
    })
    return () => {
      vigente = false
    }
  }, [gymId, recargas])

  return datos
}
