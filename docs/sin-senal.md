# La app instalada y el WOD sin señal (F0-09, F4-08)

El atleta instala la app en el celular (F0-09) y abre el WOD del día aunque no tenga señal en el box (F4-08).

## Instalar la app (F0-09)

- **Manifest:** `public/manifest.webmanifest`, con `start_url` `/`. La app instalada abre en `/`, que lleva al último gym abierto en ese celular (`src/rutas/ultimo-gym.ts`).
- **Íconos:** `public/iconos`. Es una kettlebell en el acento por defecto, sobre el fondo de la app.
  - `icono.svg` es la fuente. El dibujo cabe en el 80 % central, así que sirve también como ícono "maskable".
  - Los PNG de 192 y 512 y el `apple-touch-icon` de 180 se generaron desde ese SVG con un navegador sin ventana.
- **Botón de instalar:** la tarjeta "Instala la app" del perfil (`TarjetaInstalar`).
  - En Chrome y Edge abre el diálogo del navegador (`beforeinstallprompt`, `src/lib/instalar.ts`).
  - En iPhone explica los pasos de Safari: Compartir → Agregar a inicio.
  - Si la app ya se abrió instalada, no aparece.
- **Título:** el de la ventana es el nombre del gym.

El WOD sin señal tiene dos partes.

## 1. La app: service worker

`public/sw.js` se registra solo en producción (`src/lib/registrar-sw.ts`).

| Qué se pide | Cómo se responde |
|---|---|
| Una página (cualquier ruta) | Primero la red. Sin señal, el `index.html` guardado. |
| `/assets/*` (JS, CSS, fuentes) | Del caché; si no está, de la red, y se guarda. |
| Otros archivos del sitio | Primero la red; sin señal, el caché. |
| Supabase y otros sitios | No se tocan. |

Al instalarse guarda el `index.html` y los archivos que pide. En la primera visita, la página le manda también lo que ya cargó, por ejemplo las fuentes. Con cada versión nueva borra el JS y el CSS que ya no se usan.

El service worker nunca guarda datos de Supabase.

## 2. Los datos: el WOD de hoy en el celular

`src/wod/sin-senal.ts` guarda en `localStorage`, con el prefijo `sin-senal:`:

- **`wod:<slug>`:** el WOD de hoy, con los tipos de clase y cuáles reservó el atleta. Se guarda al entrar con señal a la sección del atleta (`LayoutAtleta`) y cada vez que carga la pantalla del WOD de hoy.
- **`gym:<slug>`:** lo público del gym (nombre, color), para dibujar la app sin señal.

Todo se borra al cerrar sesión (`SIGNED_OUT` en `ProveedorSesion`). Así no queda nada en un celular compartido.

## Qué ve el atleta sin señal

- **Con la sesión y la membresía cargadas:** la pantalla del WOD muestra la copia, con un aviso de cuándo se guardó.
- **Sin poder cargar la membresía, o con la sesión vencida:** si hay copia, sale una pantalla aparte (`WodSinSenal`) con el último WOD guardado y "Reintentar". Si no hay copia, sale el error de siempre.

La sesión se vence cuando su token pasa de una hora y no se puede renovar sin señal.

Solo se guarda lo que el atleta ya podía leer hoy: nunca un WOD de mañana (F4-03).

## Probarlo

El service worker solo existe en producción.

1. Corre `npm run build` y `npm run preview`.
2. Entra a la app con señal.
3. En DevTools, abre Network → Offline y recarga.
