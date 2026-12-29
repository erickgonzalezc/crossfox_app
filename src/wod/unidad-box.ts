import { useEffect, useState } from 'react'

import { supabase } from '@/lib/supabase'

import type { Unidad } from './wod'

/** La unidad de los pesos del box (F4-05, F4-09): la propone cada WOD nuevo. */
export function useUnidadBox(gymId: string): Unidad {
  const [unidad, setUnidad] = useState<Unidad>('kg')
  useEffect(() => {
    let vigente = true
    supabase
      .from('gyms')
      .select('configuracion')
      .eq('id', gymId)
      .single()
      .then(({ data }) => {
        const config = (data?.configuracion ?? {}) as Record<string, unknown>
        if (vigente) setUnidad(config.unidad_peso === 'lb' ? 'lb' : 'kg')
      })
    return () => {
      vigente = false
    }
  }, [gymId])
  return unidad
}
