import { useTranslation } from 'react-i18next'

import { cn } from '@/lib/utils'
import { IDIOMAS } from './index'

/** Cambia el idioma de toda la app. La elección se guarda en el navegador. */
export function SelectorIdioma({ className }: { className?: string }) {
  const { t, i18n } = useTranslation()

  return (
    <div role="group" aria-label={t('idioma.etiqueta')} className={cn('flex gap-1 text-xs', className)}>
      {IDIOMAS.map((idioma) => {
        const activo = i18n.resolvedLanguage === idioma
        return (
          <button
            key={idioma}
            type="button"
            lang={idioma}
            title={t(`idioma.${idioma}`)}
            aria-pressed={activo}
            onClick={() => void i18n.changeLanguage(idioma)}
            className={cn(
              'h-8 rounded-lg px-3 font-semibold uppercase',
              activo
                ? 'bg-primary font-bold text-primary-foreground'
                : 'bg-elevada text-muted-foreground hover:text-foreground',
            )}
          >
            {idioma}
          </button>
        )
      })}
    </div>
  )
}
