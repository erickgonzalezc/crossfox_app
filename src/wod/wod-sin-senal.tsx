import { WifiOff } from 'lucide-react'
import { useTranslation } from 'react-i18next'

import { Button } from '@/components/ui/button'
import { formatearDiaSemana, formatearFecha, formatearHora } from '@/i18n/formato'

import { ListaWods } from './lista-wods'
import type { WodGuardado } from './sin-senal'

/** Dice que es la copia guardada y de cuándo es (F4-08). */
export function AvisoCopia({ guardadoEn }: { guardadoEn: string }) {
  const { t } = useTranslation()
  const cuando = new Date(guardadoEn)
  return (
    <p className="flex items-center gap-2 rounded-xl border border-dashed px-3 py-2 text-sm text-muted-foreground">
      <WifiOff aria-hidden className="size-4 shrink-0" />
      {t('wod.copiaGuardada', { fecha: formatearFecha(cuando), hora: formatearHora(cuando) })}
    </p>
  )
}

/**
 * F4-08: sin señal, cuando la app no puede confirmar la sesión ni la
 * membresía, muestra el último WOD guardado en el celular en vez de una
 * pantalla de error. Con señal, "Reintentar" vuelve a la app normal.
 */
export function WodSinSenal({ gym, copia, hoy }: { gym: string; copia: WodGuardado; hoy: string }) {
  const { t } = useTranslation()
  return (
    <main className="mx-auto flex min-h-svh w-full max-w-md flex-col gap-4 px-5 py-6">
      <span className="text-sm font-semibold text-muted-foreground">{gym}</span>
      <div className="flex flex-col gap-1">
        <h1 className="titulo text-[30px]">{t(copia.fecha === hoy ? 'wod.deHoy' : 'wod.ultimoGuardado')}</h1>
        <span className="text-sm text-muted-foreground first-letter:uppercase">{formatearDiaSemana(copia.fecha)}</span>
      </div>
      <AvisoCopia guardadoEn={copia.guardadoEn} />
      {copia.fecha !== hoy && <p className="text-sm text-muted-foreground">{t('wod.noEsDeHoy')}</p>}
      {copia.wods.length === 0 ? (
        <p className="rounded-2xl border bg-card p-5 text-sm text-muted-foreground">{t('wod.sinWod')}</p>
      ) : (
        <ListaWods datos={copia} />
      )}
      <Button variant="outline" className="h-11 rounded-xl" onClick={() => window.location.reload()}>
        {t('errores.reintentar')}
      </Button>
    </main>
  )
}
