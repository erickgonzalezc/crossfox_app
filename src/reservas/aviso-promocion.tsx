import { PartyPopper } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'

import { Button } from '@/components/ui/button'
import { formatearDiaSemana, formatearHora } from '@/i18n/formato'

/** Las reservas cuyo aviso ya se cerró, en este dispositivo. */
const CLAVE = 'avisos-lista-vistos'

const leerVistos = (): string[] => {
  try {
    const valor: unknown = JSON.parse(localStorage.getItem(CLAVE) ?? '[]')
    return Array.isArray(valor) ? valor.filter((v): v is string => typeof v === 'string') : []
  } catch {
    return []
  }
}

/**
 * F5-07: el aviso de que se liberó un lugar y el atleta pasó solo de la lista
 * de espera a reservado. Se ve hasta que lo cierra (o hasta que la clase pasa).
 * El correo llega con las notificaciones (fase 6).
 */
export function AvisoPromocion({
  promovidas,
}: {
  promovidas: { id: string; sesion: { fecha_local: string; inicia_en: string } }[]
}) {
  const { t } = useTranslation()
  const [vistos, setVistos] = useState(leerVistos)
  const nuevas = promovidas.filter((p) => !vistos.includes(p.id))
  if (nuevas.length === 0) return null

  const cerrar = () => {
    // Solo se guardan las que siguen vigentes, para que la lista no crezca.
    const siguiente = [...new Set([...vistos.filter((v) => promovidas.some((p) => p.id === v)), ...nuevas.map((p) => p.id)])]
    localStorage.setItem(CLAVE, JSON.stringify(siguiente))
    setVistos(siguiente)
  }

  return (
    <div className="flex flex-col gap-2 rounded-2xl border border-exito p-4 text-sm" role="status">
      <p className="flex gap-2 font-semibold">
        <PartyPopper className="mt-0.5 size-4 shrink-0 text-exito" aria-hidden />
        {t('reservas.promocionTitulo', { count: nuevas.length })}
      </p>
      <ul className="flex flex-col gap-0.5 pl-6">
        {nuevas.map((p) => (
          <li key={p.id} className="first-letter:uppercase">
            {formatearDiaSemana(p.sesion.fecha_local)} · {formatearHora(new Date(p.sesion.inicia_en))}
          </li>
        ))}
      </ul>
      <Button variant="outline" className="h-9 w-fit rounded-full" onClick={cerrar}>
        {t('reservas.promocionEntendido')}
      </Button>
    </div>
  )
}
