# Publicar la versión de prueba

La primera versión de prueba (decisión del 2026-12-29) se publica así:

- **App:** Cloudflare Pages, en la dirección gratis `https://<proyecto>.pages.dev`. Cada push a `main` la vuelve a publicar (F0-03).
- **Base:** el proyecto `crossfit-dev` de Supabase. Todavía no hay proyecto de producción. Desde que entren atletas reales, dev tiene datos reales: cuidado con las pruebas.
- **Correo:** sin dominio ni SMTP propio. La confirmación por correo va apagada, y si alguien olvida su contraseña, el admin la restablece a mano (abajo).

Los pasos 1 a 3 los hace el dueño de las cuentas, en el navegador. Ninguno pide claves secretas: la llave de Supabase que va en Cloudflare es la **publishable**, que de todos modos viaja al navegador.

## 1. Cloudflare Pages

1. Entra a [dash.cloudflare.com](https://dash.cloudflare.com) (la cuenta es gratis).
2. **Workers & Pages → Create → Pages → Connect to Git**, autoriza GitHub y elige el repositorio `crossfox_app`.
3. Configuración del build:

   | Campo | Valor |
   | --- | --- |
   | Project name | `crossfox-sarchi` (da la dirección `https://crossfox-sarchi.pages.dev`) |
   | Production branch | `main` |
   | Framework preset | None |
   | Build command | `npm run build` |
   | Build output directory | `dist` |

4. **Environment variables** (para Production y Preview):

   | Variable | Valor |
   | --- | --- |
   | `VITE_SUPABASE_URL` | `https://peuppvzyvnrgsbncwjbe.supabase.co` |
   | `VITE_SUPABASE_PUBLISHABLE_KEY` | la publishable key de crossfit-dev (Supabase → Project Settings → API Keys) |

   Nunca la `secret` ni la `service_role`.

5. **Save and Deploy.** La versión de Node la toma de `.nvmrc`. Los encabezados salen de `public/_headers`. Las rutas de la app funcionan solas porque no hay `404.html` (ver `docs/rutas.md`).

Cada pull request también genera una vista previa en otra dirección `*.pages.dev`, que usa la misma base.

## 2. Supabase: direcciones permitidas

En crossfit-dev, **Authentication → URL Configuration**:

- **Site URL:** `https://crossfox-sarchi.pages.dev`
- **Redirect URLs:** agrega `https://crossfox-sarchi.pages.dev/**` y deja `http://localhost:5173/**` para seguir probando en local.

Sin esto, los enlaces de Supabase (invitaciones, recuperar contraseña) vuelven a una dirección equivocada.

## 3. Supabase: apagar la confirmación por correo

En crossfit-dev, **Authentication → Sign In / Providers → Email**, apaga **Confirm email**.

Sin SMTP propio, Supabase solo envía correos a los miembros del equipo del proyecto, y unos pocos por hora. Con la confirmación apagada, quien se registra con el enlace del gym entra de una vez y queda como atleta pendiente (F1-12). El admin lo activa al aprobar su pago, como siempre.

Si alguien pide recuperar su contraseña, la app le dice que hable con el admin cuando Supabase no puede enviarle el correo.

## 4. Restablecer una contraseña a mano

Mientras no haya SMTP propio, el admin lo hace desde el panel de Supabase:

1. **SQL Editor**, en crossfit-dev, con el correo del atleta y una contraseña temporal que el admin le dice en persona:

   ```sql
   update auth.users
   set encrypted_password = extensions.crypt('contraseña-temporal', extensions.gen_salt('bf'))
   where email = 'atleta@correo.com';
   ```

2. El atleta entra con esa contraseña y la cambia en **Perfil → Cambiar contraseña**.

## 5. Antes de invitar a los atletas

- Abre `https://crossfox-sarchi.pages.dev/crossfox-sarchi` y entra con la cuenta de admin.
- Revisa los planes, el horario de clases y el WOD de la semana.
- Comparte el enlace de registro desde el **Panel** de administración. Ese enlace lleva el código del gym.
- Instala la app en un celular (Perfil → Instalar) y prueba registrarte con un correo nuevo.
- Los textos legales (descargo, privacidad) son borradores: un abogado tiene que revisarlos antes de abrir la app a todo el gym.

## Límites del plan gratis

- Supabase pausa un proyecto gratis tras 7 días sin uso. Con atletas reservando cada día no pasa.
- Cloudflare Pages: 500 publicaciones al mes, sin límite de visitas.

## Después de la prueba

Cuando la prueba crezca: proyecto de producción en Supabase, dominio propio y correo con Resend (confirmación de cuenta y recuperar contraseña automáticos).
