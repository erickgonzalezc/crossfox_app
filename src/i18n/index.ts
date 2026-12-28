// F0-13: textos de la app separados del código, en español (principal) e inglés.
// Para cambiar o traducir un texto se edita src/i18n/textos/*.json, no las pantallas.
import i18n from 'i18next'
import LanguageDetector from 'i18next-browser-languagedetector'
import { initReactI18next } from 'react-i18next'

import en from './textos/en.json'
import es from './textos/es.json'

export const IDIOMAS = ['es', 'en'] as const
export type Idioma = (typeof IDIOMAS)[number]

void i18n
  .use(LanguageDetector)
  .use(initReactI18next)
  .init({
    resources: { es: { translation: es }, en: { translation: en } },
    supportedLngs: IDIOMAS,
    nonExplicitSupportedLngs: true, // es-CR → es, en-US → en
    fallbackLng: 'es',
    // Primero la elección guardada del usuario; si no hay, el idioma del celular.
    detection: {
      order: ['localStorage', 'navigator'],
      lookupLocalStorage: 'idioma',
      caches: ['localStorage'],
    },
    interpolation: { escapeValue: false }, // React ya escapa el texto
  })

// El atributo lang del HTML sigue al idioma (lectores de pantalla, traductor del navegador).
const actualizarLang = (idioma: string) => {
  document.documentElement.lang = idioma
}
actualizarLang(i18n.resolvedLanguage ?? 'es')
i18n.on('languageChanged', actualizarLang)

export default i18n
