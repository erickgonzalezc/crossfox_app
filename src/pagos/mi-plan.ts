import { useEffect, useState } from 'react'

import { fechaHoy } from '@/i18n/formato'
import { supabase } from '@/lib/supabase'
import { useMembresia } from '@/sesion/contexto-membresia'

/** Días antes del vencimiento en que se avisa "por vencer" (F2-08). */
export const DIAS_AVISO = 3

export type MembresiaPropia = {
  id: string
  plan_nombre: string
  inicio: string
  fin: string
  tipo_limite: string
  clases_restantes: number | null
}

export type PagoPropio = {
  id: string
  monto: number
  moneda: 'CRC' | 'USD'
  fecha_pago: string
  metodo: string
  estado: 'pendiente' | 'aprobado' | 'rechazado'
  motivo_rechazo: string | null
  comprobante_path: string | null
  creado_en: string
  plan: string | null
}

/** activa | por_vencer | vencida | sin_plan, calculado con la fecha de hoy del gym. */
export type Situacion = 'activa' | 'por_vencer' | 'vencida' | 'sin_plan'

export type MiPlan = {
  actual: MembresiaPropia | null
  programada: MembresiaPropia | null
  ultimaVencida: MembresiaPropia | null
  situacion: Situacion
  /** Días que quedan, contando hoy (vence hoy = 1). */
  diasRestantes: number | null
  pagoPendiente: PagoPropio | null
  pagos: PagoPropio[]
}

const dias = (desde: string, hasta: string) =>
  Math.round((Date.parse(`${hasta}T00:00:00Z`) - Date.parse(`${desde}T00:00:00Z`)) / 86_400_000)

/**
 * El plan y los pagos del atleta con sesión (F2-05, F2-08, F2-09). El estado
 * no se guarda: sale de las fechas, así cambia solo al llegar el día.
 */
export function useMiPlan(recargas = 0): { cargando: boolean; error: boolean; plan: MiPlan | null } {
  const { id: miembroId } = useMembresia()
  const [estado, setEstado] = useState<{ cargando: boolean; error: boolean; plan: MiPlan | null }>({
    cargando: true,
    error: false,
    plan: null,
  })

  useEffect(() => {
    let vigente = true
    Promise.all([
      supabase
        .from('membresias')
        .select('id, plan_nombre, inicio, fin, tipo_limite, clases_restantes')
        .eq('miembro_id', miembroId)
        .eq('estado', 'vigente')
        .order('inicio'),
      supabase
        .from('pagos')
        .select('id, monto, moneda, fecha_pago, metodo, estado, motivo_rechazo, comprobante_path, creado_en, planes(nombre)')
        .eq('miembro_id', miembroId)
        .order('creado_en', { ascending: false })
        .limit(24),
    ]).then(([m, p]) => {
      if (!vigente) return
      if (m.error || p.error) {
        setEstado({ cargando: false, error: true, plan: null })
        return
      }
      const hoy = fechaHoy()
      const membresias = m.data
      const actual = membresias.find((x) => x.inicio <= hoy && hoy <= x.fin) ?? null
      const programada = membresias.find((x) => x.inicio > hoy) ?? null
      const ultimaVencida = membresias.filter((x) => x.fin < hoy).at(-1) ?? null
      const diasRestantes = actual ? dias(hoy, actual.fin) + 1 : null
      const situacion: Situacion = actual
        ? !programada && diasRestantes !== null && diasRestantes <= DIAS_AVISO
          ? 'por_vencer'
          : 'activa'
        : ultimaVencida
          ? 'vencida'
          : 'sin_plan'
      const pagos: PagoPropio[] = p.data.map(({ planes, ...pago }) => ({
        ...pago,
        moneda: pago.moneda as PagoPropio['moneda'],
        estado: pago.estado as PagoPropio['estado'],
        plan: planes?.nombre ?? null,
      }))
      setEstado({
        cargando: false,
        error: false,
        plan: {
          actual,
          programada,
          ultimaVencida,
          situacion,
          diasRestantes,
          pagoPendiente: pagos.find((x) => x.estado === 'pendiente') ?? null,
          pagos,
        },
      })
    })
    return () => {
      vigente = false
    }
  }, [miembroId, recargas])

  return estado
}
