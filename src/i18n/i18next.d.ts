// Tipos de las llaves de texto: t('nav.reservaz') es un error de compilación.
import 'i18next'

import type es from './textos/es.json'

declare module 'i18next' {
  interface CustomTypeOptions {
    defaultNS: 'translation'
    resources: { translation: typeof es }
  }
}
