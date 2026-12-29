import { UserX } from 'lucide-react'
import { useEffect, useState } from 'react'
import { useTranslation } from 'react-i18next'

import { supabase } from '@/lib/supabase'

/**
 * F5-03 y F5-05: si el atleta no vino a una clase sin cancelar, hoy no puede
 * reservar. Se le avisa antes de que lo intente y, si tiene un plan de
 * paquete, que esa clase se le contó como usada.
 */
export function AvisoFalta({ miembroId, hoy, recargas }: { miembroId: string; hoy: string; recargas: number }) {
  const { t } = useTranslation()
  const [falta, setFalta] = useState<{ consumio: boolean } | null>(null)

  useEffect(() => {
    let vigente = true
    supabase
      .from('penalizaciones')
      .select('reserva_id')
      .eq('miembro_id', miembroId)
      .eq('fecha', hoy)
      .is('levantada_en', null)
      .limit(1)
      .then(async ({ data }) => {
        const pena = data?.[0]
        if (!vigente) return
        if (!pena) return setFalta(null)
        const reserva = pena.reserva_id
          ? (await supabase.from('reservas').select('desconto_clase').eq('id', pena.reserva_id).maybeSingle()).data
          : null
        if (vigente) setFalta({ consumio: reserva?.desconto_clase ?? false })
      })
    return () => {
      vigente = false
    }
  }, [miembroId, hoy, recargas])

  if (!falta) return null
  return (
    <p className="flex gap-2 rounded-2xl border border-destructive p-4 text-sm" role="status">
      <UserX className="mt-0.5 size-4 shrink-0 text-destructive" aria-hidden />
      <span>
        {t('reservas.falta')}
        {falta.consumio && ` ${t('reservas.faltaPaquete')}`}
      </span>
    </p>
  )
}
