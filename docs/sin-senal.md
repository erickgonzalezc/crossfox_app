# El WOD sin señal (F4-08)

El atleta abre el WOD del día aunque no tenga señal en el box. Tiene dos partes.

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
