# Rutas y URL (F0-14)

Toda la app vive en **un solo dominio**, y el gym va en la primera parte de la URL desde la primera versión. Así, cuando haya más gyms (F9-01), cada uno ya tiene su dirección sin cambiar la app.

## Mapa

| URL | Sección | Pantalla | Ticket |
|---|---|---|---|
| `/` | — | Lleva al último gym abierto en el celular (es donde arranca la app instalada, F0-09); si no hay, pide entrar con el enlace del gym | — |
| `/{gym}/entrar` | Acceso | Iniciar sesión | F1-01 |
| `/{gym}/recuperar` | Acceso | Pedir el enlace para poner una contraseña nueva | F1-09 |
| `/{gym}/nueva-clave` | Acceso | Poner la contraseña nueva: llega el enlace del correo, o desde el perfil | F1-09 |
| `/{gym}/invitacion` | Acceso | Abrir la invitación de un coach (`?token=...`) y aceptarla | F1-04 |
| `/{gym}/registro` | Acceso | Crear cuenta con el enlace del gym (`?codigo=...`); sin código, la pantalla lo pide | F1-11 |
| `/{gym}` | Atleta | Inicio; mientras el perfil no esté completo, bienvenida con lo que falta | F1-14 |
| `/{gym}/reservas` | Atleta | Calendario y reservas | F3-07 |
| `/{gym}/wod` | Atleta | WOD del día | F4-04 |
| `/{gym}/muro` | Atleta | Muro del gym | F7-07 |
| `/{gym}/perfil` | Atleta | Perfil: datos básicos y foto | F1-05 |
| `/{gym}/perfil/salud` | Atleta | Ficha de salud | F1-06 |
| `/{gym}/perfil/contactos` | Atleta | Contactos de emergencia | F1-07 |
| `/{gym}/perfil/consentimientos` | Atleta | Descargo y permiso de datos de salud | F1-08 |
| `/{gym}/perfil/datos` | Atleta | Descargar sus datos o pedir que los borren | F1-17 |
| `/{gym}/pagos` | Atleta | Mi plan, reportar un pago con su comprobante e historial de pagos. Se llega desde Inicio y Perfil | F2-05, F2-09 |
| `/{gym}/admin` | Admin | Hoy: las clases del día, quién va, reservar para mí y a nombre de un atleta; al admin, además, pagos por revisar y enlace de registro. El resumen del gym llega después | F3-09, F6-01 |
| `/{gym}/admin/clases` | Admin | Plantillas y sesiones | F3-01 |
| `/{gym}/admin/wod` | Admin | Editor de WOD | F4-02 |
| `/{gym}/admin/atletas` | Admin | Lista de atletas | F6-02 |
| `/{gym}/admin/pagos` | Admin (solo rol admin) | Bandeja de pagos: ver el comprobante, aprobar (con la fecha de inicio) o rechazar con motivo; los revisados hace poco | F2-07 |
| `/{gym}/admin/planes` | Coach (solo ver) y admin | Crear, editar, desactivar y reactivar planes; tipos de clase | F2-02 |
| `/{gym}/admin/muro` | Admin | Publicar en el muro | F7-07 |
| `/{gym}/admin/equipo` | Admin (solo rol admin) | Invitar coaches, asignar roles y estado, y asignar o renovar el plan | F1-04, F2-04 |
| `/{gym}/admin/perfil` (y `/salud`, `/contactos`, `/consentimientos`, `/datos`) | Coach y admin | Mi perfil: las mismas pantallas del perfil del atleta, sin salir de la administración | F1-05 |

Las pantallas que todavía no existen son un marcador que indica el ticket que las construye. Las rutas están en [src/rutas/router.tsx](../src/rutas/router.tsx), y las pantallas arman los enlaces con [src/rutas/rutas.ts](../src/rutas/rutas.ts), nunca escribiendo la URL a mano.

## La sección admin no es seguridad

`/{gym}/admin` es la sección de coaches y admin, pero la URL solo cambia lo que se ve. Quién puede leer o cambiar cada dato lo deciden el rol y RLS en la base de datos ([reglas-de-acceso.md](reglas-de-acceso.md)). La app lo refleja como ayuda, no como protección:

- Las secciones con sesión cargan la membresía del gym una vez. Si no hay sesión, si no soy miembro o si estoy inactivo, llevan a `/{gym}/entrar`, que explica cada caso.
- `/{gym}/admin` muestra "Sin acceso" a quien no tenga el rol coach o admin, con un botón a su inicio.
- Coach y admin tienen en el encabezado un botón para pasar de la vista de atleta a la de admin y al revés.

## Slug del gym

El slug es el nombre del gym en la URL, por ejemplo `crossfit-tal`. Las reglas están en [src/rutas/slug.ts](../src/rutas/slug.ts), y la tabla `gyms` las repetirá como restricción en F1-02:

- De 3 a 40 caracteres: minúsculas sin tildes, números y guiones.
- Sin guion al inicio, al final ni dos seguidos.
- No puede ser una palabra reservada, como `admin`, `api`, `assets`, `entrar`, `registro` o `privacidad`. Esas palabras se guardan para rutas de la app y archivos del sitio.

Una URL con un slug inválido muestra "página no encontrada". Un slug válido que no corresponde a ningún gym también mostrará eso, cuando en F1-02 la app empiece a buscar el gym en la base.

## En Cloudflare Pages (F0-03)

La app es de una sola página (SPA): el navegador siempre recibe `index.html` y React Router dibuja la pantalla según la URL. Cloudflare Pages sirve `index.html` en cualquier ruta que no sea un archivo, siempre que el sitio no tenga un `404.html`. No hay que configurar nada más. El servidor de desarrollo de Vite ya hace lo mismo.
