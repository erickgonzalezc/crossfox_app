# Publicar la versión de prueba

La primera versión de prueba (decisión del 2026-12-29) se publica así:

- **App:** Cloudflare Pages, en la dirección gratis `https://<proyecto>.pages.dev`. Cada push a `main` la vuelve a publicar (F0-03).
- **Base:** el proyecto `crossfit-dev` de Supabase. Todavía no hay proyecto de producción. Desde que entren atletas reales, dev tiene datos reales: cuidado con las pruebas.
- **Sin correos (F1-18):** la confirmación por correo está apagada. Quien olvida su contraseña se la pide al admin, que le genera una temporal en **Equipo**. Al entrar con ella, la app le pide poner la suya.

Los pasos los hace el dueño de las cuentas, en el navegador. La llave de Supabase que va en Cloudflare es la **publishable**, que de todos modos viaja al navegador. Ninguna clave secreta va a Cloudflare ni al repositorio.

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

## 3. Sin correos: apagar la confirmación

Sin SMTP propio, Supabase solo envía correos a los miembros del equipo del proyecto, y unos pocos por hora. Por eso la versión de prueba no envía ninguno:

1. En crossfit-dev, **Authentication → Sign In / Providers → Email** → apaga **Confirm email** y guarda.
2. El atleta se registra y entra de una vez. Su cuenta queda **pendiente** hasta que el admin la activa en **Equipo** (al asignarle el plan).

Antes de activar una cuenta, el admin revisa con la persona que el correo que se ve en **Equipo** es el suyo y está bien escrito. Sin confirmación por correo, alguien podría registrarse con un correo ajeno: el filtro es que el admin no activa a quien no conoce.

## 4. Contraseña olvidada

**Coach o atleta (F1-18):** el admin abre **Equipo**, busca a la persona y toca **Contraseña temporal** → **Generar contraseña**.

- La contraseña se muestra una sola vez: el admin la copia y se la da en persona o por WhatsApp.
- Se cierran las sesiones abiertas de esa cuenta y la contraseña anterior deja de servir.
- Al entrar con la temporal, la app no deja hacer nada hasta poner una contraseña propia.
- Mientras no la cambie, Equipo muestra "Tiene una contraseña temporal sin cambiar".

No sirve para un admin ni para una cuenta que también es de otro gym. Para esos casos, el dueño del proyecto de Supabase lo hace a mano:

1. **SQL Editor**, en crossfit-dev, con el correo de la cuenta y una contraseña temporal que le dice en persona:

   ```sql
   update auth.users
   set encrypted_password = extensions.crypt('contraseña-temporal', extensions.gen_salt('bf'))
   where email = 'admin@correo.com';
   ```

2. La persona entra con esa contraseña y la cambia en **Perfil → Cambiar contraseña**.

## 5. Antes de invitar a los atletas

- Abre `https://crossfox-sarchi.pages.dev/crossfox-sarchi` y entra con la cuenta de admin.
- Revisa los planes, el horario de clases y el WOD de la semana.
- Comparte el enlace de registro desde el **Panel** de administración. Ese enlace lleva el código del gym.
- Instala la app en un celular (Perfil → Instalar) y prueba registrarte con un correo nuevo.
- Con esa cuenta de prueba: actívala en **Equipo**, genérale una contraseña temporal, entra con ella y confirma que la app te pide poner la tuya.
- Los textos legales (descargo, privacidad) son borradores: un abogado tiene que revisarlos antes de abrir la app a todo el gym.

## Límites del plan gratis

- Supabase pausa un proyecto gratis tras 7 días sin uso. Con atletas reservando cada día no pasa.
- Cloudflare Pages: 500 publicaciones al mes, sin límite de visitas.

## Después de la prueba

Cuando la prueba crezca: proyecto de producción en Supabase, dominio propio y correo con Resend (los correos salen del dominio del gym y caen menos en spam). Con correo, se puede volver a encender la confirmación y la recuperación por enlace, que la app ya no muestra.
