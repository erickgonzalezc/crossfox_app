# Publicar la versión de prueba

La primera versión de prueba (decisión del 2026-12-29) se publica así:

- **App:** Cloudflare Pages, en la dirección gratis `https://<proyecto>.pages.dev`. Cada push a `main` la vuelve a publicar (F0-03).
- **Base:** el proyecto `crossfit-dev` de Supabase. Todavía no hay proyecto de producción. Desde que entren atletas reales, dev tiene datos reales: cuidado con las pruebas.
- **Correo:** una cuenta de Gmail del gym como SMTP de Supabase. Sin dominio propio, la confirmación de cuenta y la recuperación de contraseña funcionan solas.

Los pasos los hace el dueño de las cuentas, en el navegador. La llave de Supabase que va en Cloudflare es la **publishable**, que de todos modos viaja al navegador. La única clave secreta es la contraseña de aplicación de Gmail: se escribe directo en Supabase y no se comparte con nadie ni va al repositorio.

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

## 3. Correo con Gmail (SMTP)

Sin SMTP propio, Supabase solo envía correos a los miembros del equipo del proyecto, y unos pocos por hora: un atleta real no recibiría la confirmación ni el enlace para recuperar su contraseña.

1. **Cuenta de Gmail del gym** (por ejemplo, una dedicada a la app). Los correos salen de esa dirección.
2. **Verificación en dos pasos:** [myaccount.google.com](https://myaccount.google.com) → Seguridad → Verificación en dos pasos → activar.
3. **Contraseña de aplicación:** [myaccount.google.com/apppasswords](https://myaccount.google.com/apppasswords) → nombre "Supabase CrossFox" → Crear. Google muestra 16 letras una sola vez: cópialas sin espacios.
4. En crossfit-dev, **Authentication → Emails → SMTP Settings → Enable custom SMTP**:

   | Campo | Valor |
   | --- | --- |
   | Sender email | la dirección de Gmail |
   | Sender name | `CrossFox Training Sarchí` |
   | Host | `smtp.gmail.com` |
   | Port | `465` |
   | Username | la dirección de Gmail completa |
   | Password | la contraseña de aplicación (no la de Gmail) |

5. **Confirm email** queda encendido (Authentication → Sign In / Providers → Email).
6. **Plantillas en español:** Authentication → Emails → Templates. Las de "Confirm signup" y "Reset password" están abajo.
7. **Límite de envíos:** Authentication → Rate Limits. Con SMTP propio, Supabase permite 30 correos por hora por defecto; para la prueba alcanza. Gmail permite unos 500 por día.

Si Gmail deja de enviar (por ejemplo, porque se revocó la contraseña de aplicación), la app le dice al atleta que hable con el admin, y el admin restablece la contraseña a mano (paso 4 de abajo).

### Plantilla "Confirm signup"

Asunto: `Confirma tu cuenta en CrossFox Training Sarchí`

```html
<h2>¡Bienvenido a CrossFox Training Sarchí!</h2>
<p>Toca el botón para confirmar tu correo y entrar a la app:</p>
<p><a href="{{ .ConfirmationURL }}">Confirmar mi cuenta</a></p>
<p>Si no te registraste, ignora este correo.</p>
```

### Plantilla "Reset password"

Asunto: `Recupera tu contraseña de CrossFox Training Sarchí`

```html
<h2>Recupera tu contraseña</h2>
<p>Toca el botón para poner una contraseña nueva:</p>
<p><a href="{{ .ConfirmationURL }}">Poner una contraseña nueva</a></p>
<p>Si no lo pediste, ignora este correo: tu contraseña no cambia.</p>
```

## 4. Restablecer una contraseña a mano (si el correo falla)

El admin lo hace desde el panel de Supabase:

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

Cuando la prueba crezca: proyecto de producción en Supabase, dominio propio y correo con Resend en vez de Gmail (los correos salen del dominio del gym y caen menos en spam).
