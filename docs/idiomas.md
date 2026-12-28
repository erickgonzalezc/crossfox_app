# Idiomas (F0-13)

La app está en **español** (idioma principal) e **inglés**. Ningún texto visible se escribe dentro de las pantallas: todos viven en archivos JSON, uno por idioma.

| Archivo | Contenido |
|---|---|
| [src/i18n/textos/es.json](../src/i18n/textos/es.json) | Español. Es la referencia: toda llave nueva se agrega aquí primero. |
| [src/i18n/textos/en.json](../src/i18n/textos/en.json) | Inglés. Debe tener exactamente las mismas llaves. |

## Cambiar o traducir un texto

Se edita solo el JSON, sin tocar las pantallas. Por ejemplo, para que la pestaña "Muro" diga "Comunidad", se cambia `nav.muro` en `es.json`.

## Agregar un texto nuevo

1. Agregar la llave en `es.json` y en `en.json`, en la misma sección.
2. En la pantalla, usar `t('seccion.llave')` con `useTranslation()` de `react-i18next`.

Dos protecciones evitan errores:

- **Al compilar:** una llave mal escrita, como `t('nav.reservaz')`, es un error de tipos que sugiere la correcta.
- **En CI:** `npm run textos:verificar` falla si un idioma tiene llaves de más o de menos respecto al español.

## Qué idioma ve cada persona

1. El que eligió en el selector de idioma, guardado en su navegador.
2. Si no eligió ninguno, el de su celular o computadora (`es-CR` usa español, `en-US` usa inglés).
3. Si es otro idioma, español.

## Fechas, horas y dinero

Se formatean con [src/i18n/formato.ts](../src/i18n/formato.ts), según el idioma y siempre en hora de Costa Rica:

| Función | Español | Inglés |
|---|---|---|
| `formatearFecha` | lunes, 28 de diciembre | Monday, December 28 |
| `formatearHora` | 6:00 a. m. | 6:00 AM |
| `formatearMonto` | ₡25 000 | ₡25,000 |

En F1-02 la zona horaria y la moneda pasarán a leerse de la configuración del gym.
