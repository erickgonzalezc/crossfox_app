import { Download, Share, SquarePlus } from 'lucide-react'
import { useTranslation } from 'react-i18next'

import { Button } from '@/components/ui/button'
import { instalar, useInstalacion } from '@/lib/instalar'

/**
 * F0-09: invita a instalar la app. En Android (y Chrome o Edge de escritorio)
 * abre el diálogo del navegador; en iPhone explica los pasos de Safari. Si ya
 * está instalada, o el navegador no puede instalarla, no se muestra.
 */
export function TarjetaInstalar() {
  const { t } = useTranslation()
  const estado = useInstalacion()
  if (estado === 'instalada' || estado === 'no') return null

  return (
    <div className="flex flex-col gap-2 rounded-2xl border bg-card p-4">
      <div className="flex items-start gap-3">
        <img src="/iconos/icono-192.png" alt="" className="size-11 shrink-0 rounded-xl" />
        <div className="flex flex-col gap-0.5">
          <span className="font-semibold">{t('instalar.titulo')}</span>
          <span className="text-sm text-muted-foreground">{t('instalar.detalle')}</span>
        </div>
      </div>
      {estado === 'disponible' ? (
        <Button className="h-11 rounded-xl font-bold" onClick={() => void instalar()}>
          <Download aria-hidden />
          {t('instalar.boton')}
        </Button>
      ) : (
        <ol className="flex flex-col gap-1.5 text-sm">
          <li className="flex items-center gap-2">
            <Share aria-hidden className="size-4 shrink-0 text-primary" />
            {t('instalar.ios1')}
          </li>
          <li className="flex items-center gap-2">
            <SquarePlus aria-hidden className="size-4 shrink-0 text-primary" />
            {t('instalar.ios2')}
          </li>
        </ol>
      )}
    </div>
  )
}
