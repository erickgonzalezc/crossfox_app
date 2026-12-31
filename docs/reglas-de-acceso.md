# Reglas de acceso por rol y RLS (F0-07)

Define qué puede leer y cambiar cada rol en cada tabla del [modelo de datos](modelo-de-datos.md), y las convenciones para escribir las políticas de RLS. Las políticas se crean en cada fase, junto con sus tablas. La primera vez será en F1-02.

Estado: **decisiones tomadas el 2026-12-28 (ver la última sección), pendiente de aprobación final.**

## Principios

1. **Todo cerrado por defecto.** Cada tabla de `public` tiene RLS activado desde la migración que la crea. Una tabla sin política no devuelve nada.
2. **La seguridad vive en la base, no en la pantalla.** La URL de administración solo cambia lo que se ve; quien decide es RLS. Un atleta que llama directo a la API recibe exactamente lo mismo que ve en la app.
3. **Las acciones con reglas de negocio pasan por funciones.** Reservar, cancelar, aprobar pagos, marcar asistencia o levantar una penalización no se hacen con `insert` o `update` directos sobre la tabla. Se hacen con funciones de Postgres que validan las reglas, escriben en una sola transacción y registran la auditoría.
4. **Siempre dentro del gym.** Toda política compara el `gym_id` de la fila con los gyms del usuario. Un admin de un gym no ve nada de otro.
5. **Los roles se leen de la tabla `miembros`, no del token de sesión.** Si el admin quita un rol, el cambio aplica en la siguiente consulta, sin esperar a que el usuario cierre sesión.

## Quién es quién

| Rol de Postgres | Quién es | Acceso |
|---|---|---|
| `anon` | Visitante sin sesión | Ninguna tabla. Solo dos funciones públicas: ver el nombre y el logo del gym por su `slug`, y validar un código de registro (F1-11). |
| `authenticated` | Cualquier persona con sesión | Lo que le permitan sus filas en `miembros`, según la matriz de abajo. |
| `service_role` | Tareas del servidor (`pg_cron`, funciones Edge) | Salta RLS. Nunca llega al navegador. |

Dentro de `authenticated`, los roles del gym (`miembros.roles`) son **atleta**, **coach** y **admin**, y una persona puede tener varios. Lo que permite cada rol se suma: un coach que también es atleta tiene los permisos de ambos.

Una persona con `estado = 'inactivo'` no tiene ningún permiso en ese gym. Con `estado = 'pendiente'` puede completar su perfil, su ficha de salud y sus contactos, y reportar un pago, pero no puede reservar.

## Funciones de apoyo

Viven en un esquema `privado`, que la API de Supabase no expone. Son `security definer` y `stable`, con `search_path` vacío para que nadie pueda suplantar tablas.

| Función | Devuelve |
|---|---|
| `privado.mi_miembro(gym_id)` | El `id` de mi fila en `miembros` de ese gym, si estoy activo o pendiente |
| `privado.tengo_rol(gym_id, rol)` | `true` si tengo ese rol en ese gym y estoy activo |
| `privado.soy_staff(gym_id)` | `true` si soy coach o admin en ese gym |
| `privado.es_mi_atleta(gym_id, miembro_id)` | `true` si soy staff y ese atleta tiene una reserva (no cancelada) en cualquier clase del gym, desde ayer hasta 7 días adelante |
| `privado.hoy(gym_id)` | La fecha de hoy en la zona horaria del gym |

Así se ve una política típica:

```sql
create policy "atleta lee sus pagos; admin lee todos"
on public.pagos for select to authenticated
using (
  miembro_id = (select privado.mi_miembro(gym_id))
  or (select privado.tengo_rol(gym_id, 'admin'))
);
```

El `(select ...)` alrededor de cada función no es decorativo: hace que Postgres la evalúe una vez por consulta, no una vez por fila.

## Matriz de permisos

**L** = leer · **C** = crear · **E** = editar · **B** = borrar · **F** = solo a través de una función con reglas · **—** = sin acceso.

"Propio" significa las filas del mismo atleta (`miembro_id` = yo).

### Gym y personas

| Tabla | Atleta | Coach | Admin |
|---|---|---|---|
| `gyms` | L (su gym, sin el código de registro) | L (sin el código) | L, E; leer y cambiar el código por F |
| `miembros` | L, E propio (solo datos de perfil); nombre y foto de quienes van a su misma clase, por F | L (todos los del gym) | L, E; roles y estado por F |
| `invitaciones` | — | — | L (sin el hash del token); crear y anular por F |
| `fichas_salud` | L, C, E propio | F, de sus atletas (queda en auditoría) | F (queda en auditoría) |
| `contactos_emergencia` | L, C, E, B propio | L de sus atletas | L |
| `consentimientos` | L propio; aceptar y revocar por F | — | L |
| `solicitudes_datos` | L propio; exportar y pedir eliminación por F | — | L; resolver por F |

- **El código de registro solo lo ve el admin (F1-11).** El permiso de lectura de `gyms` es por columna y deja fuera `codigo_registro`. El admin lo lee con `mi_codigo_registro()` y lo cambia con `rotar_codigo_registro()`. Antes de mostrar el formulario, `/registro` pregunta con `codigo_registro_valido()` si el código sirve: la respuesta es sí o no, nunca el código. `unirme_al_gym()` exige el código vigente a quien todavía no es miembro.
- **Invitaciones (F1-04):** el admin crea un enlace con `crear_invitacion(gym, correo, roles)`. La base guarda solo el hash del token. El enlace sirve una vez, vence en 7 días y solo lo acepta la cuenta con ese correo, con `aceptar_invitacion()`, que la deja activa con esos roles (o se los suma si ya era miembro). `invitacion_publica()` le muestra a quien tiene el enlace para qué correo y roles es.
- **Datos personales (F1-17):** `exportar_mis_datos()` devuelve todo lo del atleta en ese gym y registra la solicitud como resuelta. `pedir_eliminacion()` deja una solicitud pendiente (una a la vez). El admin la resuelve con `resolver_eliminacion()`: al aprobar se borran nombre, teléfono, fecha de nacimiento, foto, ficha de salud y contactos, se revocan los permisos de salud y la cuenta queda inactiva; se conservan la constancia de los consentimientos y la auditoría. Rechazar exige un motivo. La foto la borra la app con la API de Storage antes de aprobar.
- **Contraseña temporal (F1-18):** la versión de prueba no envía correos, así que quien olvida su contraseña se la pide al admin. `generar_clave_temporal(miembro)` es solo del admin del gym y solo para coaches y atletas de su gym: no para un admin, tampoco él mismo, ni para quien también es miembro de otro gym, porque el admin de un gym no debe poder entrar a la cuenta que esa persona usa en otro. La base genera 10 caracteres aleatorios, los guarda con bcrypt en `auth.users`, cierra las sesiones abiertas de esa cuenta y devuelve la contraseña una sola vez. La auditoría guarda quién la generó, nunca la contraseña. La cuenta queda marcada en `app_metadata.clave_temporal_en`, que el usuario no puede cambiar, y la app no deja usar nada hasta poner una contraseña propia. Un trigger en `auth.users` quita la marca en cuanto la contraseña cambia por otra vía. El admin ve en Equipo quién tiene una contraseña temporal sin cambiar (`miembros_con_correo()`).
- **Roles y estado** solo los cambia el admin con `asignar_roles(miembro, roles, estado)`, que deja auditoría y nunca deja al gym sin un admin activo.
- **El atleta no puede cambiar sus propios roles ni su estado.** El permiso de `update` sobre `miembros` se da solo por columna (nombre, apellidos, teléfono, fecha de nacimiento, foto).
- **Ni el coach ni el admin leen `fichas_salud` directo.** La consultan con `leer_ficha_salud(miembro_id)`, que registra cada consulta en la auditoría, como pide F1-16. Crear y editar la ficha también queda en la auditoría, con un trigger. El resumen `alerta_coach` le llega al coach en el pase de lista (F5-11) sin abrir la ficha.
- **Consentimientos (F1-08):** se aceptan con `aceptar_consentimiento()` y se revocan con `revocar_consentimiento()`, que solo aceptan la versión vigente del texto (`privado.version_vigente()`) y dejan auditoría. Revocar pone fecha a `revocado_en`, nunca borra la fila. El descargo no se revoca. Revocar el permiso de datos de salud borra la ficha de salud.
- **Perfil completo (F1-07):** `miembros.perfil_completo_en` solo lo marca `completar_perfil()`, que devuelve lo que falta: nombre, al menos un contacto de emergencia, el descargo vigente y la ficha de salud. Borrar el último contacto o retirar el permiso de datos de salud deja el perfil incompleto otra vez. Cada atleta tiene hasta 3 contactos.
- **La ficha de salud exige el permiso de datos de salud vigente** para crearse o editarse (`privado.tiene_consentimiento()`).
- **"Sus atletas" del coach** los decide `privado.es_mi_atleta()` (F3-09): quien tiene una reserva en cualquier clase del gym, de ayer a 7 días adelante. Solo de ellos lee el coach la ficha de salud (queda en la auditoría) y los contactos de emergencia.

### Planes y pagos

| Tabla | Atleta | Coach | Admin |
|---|---|---|---|
| `planes`, `planes_tipos_clase` | L (activos) | L | L, C, E |
| `membresias` | L propio | L estado (vigente o no, sin precio) | L; crear y extender por F |
| `congelamientos` | L propio | — | L; crear y anular por F |
| `pagos` | L propio; reportar por F | — | L; aprobar y rechazar por F |

- **Pagos (F2-05):** nadie escribe la tabla directo. El atleta reporta con `reportar_pago()`: SINPE, transferencia o tarjeta, con fecha de hasta 60 días atrás, un plan activo y el comprobante ya subido a su carpeta; queda pendiente, y solo puede tener uno en revisión. El admin registra el efectivo con `registrar_pago_efectivo()`: queda aprobado y crea la membresía en el mismo paso. El admin revisa los pendientes con `aprobar_pago()` (crea la membresía; un segundo clic devuelve la misma, F2-11) y `rechazar_pago()` (exige un motivo que el atleta ve; después puede reportar otro). `periodo_de_pago()` dice qué fechas cubriría un pago; lo pide el atleta para sí o el admin para su gym. La exportación de datos incluye membresías y pagos.
- **Estado y congelamientos (F2-08, F2-12):** `estado_membresias()` da a cada atleta su propia fila y al staff la de todo el gym: el estado, las fechas, los días y clases que quedan, sin precios. Solo el admin congela (`congelar_membresia()`), anula un congelamiento que no ha empezado (`anular_congelamiento()`) y consulta cuántos días le quedan a un atleta en el año (`dias_congelables()`). Las reglas viven en `gyms.configuracion`, que solo el admin edita.
- **Membresías (F2-03):** nadie escribe la tabla directo; la crean y la cambian funciones del admin (F2-04, F2-07). `asignar_plan()` crea una y, si la cuenta estaba pendiente, la activa; `cancelar_membresia()` la marca cancelada; `inicio_sugerido()` dice qué fecha de inicio propone la regla de renovación. Las tres son solo para el admin del gym. El coach todavía no la lee: sabrá si un atleta de su clase está al día con una función que solo responde sí o no, en la fase 3.
- **Planes (F2-01):** el atleta ve los planes activos, también si su cuenta está pendiente, porque necesita elegir un plan para pagar. El coach los ve todos. Solo el admin crea y edita planes y tipos de clase, y nadie los borra: se desactivan. Que un plan sea pase (F2-13) se elige al crearlo: no hay permiso para cambiarlo después.

### Clases y reservas

| Tabla | Atleta | Coach | Admin |
|---|---|---|---|
| `tipos_clase`, `plantillas_clase` | L | L | L, C, E |
| `feriados` | L | L | L; registrar y quitar por F |
| `sesiones` | L | L; cambiar coach por F | L; cancelar o modificar por F |
| `reservas` | L propio; reservar y cancelar por F | L (todas las del gym); reservar, cancelar y pasar lista por F | L; todo por F |
| `reservas_recurrentes` | L, C, E, B propio | — | L |
| `penalizaciones` | L propio | L (todas las del gym) | L; levantar por F |

- **Horario (F3-01):** todos los miembros del gym leen las plantillas, también con la cuenta pendiente. Solo el admin las crea y edita, y nadie las borra: se desactivan.
- **Sesiones (F3-02):** todos los miembros del gym las leen, también con la cuenta pendiente. Nadie las escribe directo: las crea la tarea diaria desde las plantillas, y las cambian funciones (F3-03): `modificar_sesion()`, `cancelar_sesion()`, `reactivar_sesion()` y `crear_sesion()` son solo del admin; `cambiar_coach_sesion()` es de coach y admin, para cubrir una clase.
- **Reservas (F3-04):** nadie escribe `reservas` ni `penalizaciones` directo. Se reserva con `reservar_clase()`, que aplica todas las reglas con la sesión bloqueada, y se cancela con `cancelar_reserva()`: el atleta la suya; un coach o el admin del gym a su nombre, con las mismas reglas y en la auditoría. `cupos_sesiones()` da a cualquier miembro del gym cuántos lugares hay ocupados y si uno es suyo, sin decir quiénes son.
- **Canal de cupos (F3-08):** una política en `realtime.messages` deja oír el canal `cupos:<gym_id>` solo a los miembros de ese gym (`privado.puedo_oir_canal()`). No hay política de insert: nadie publica en él desde la app. El aviso lleva solo el id de la sesión, nunca quién reservó.
- **Pase de lista (F5-01):** coach y admin marcan cada reserva como asistió o no vino con `marcar_asistencia()`. Se puede desde 15 minutos antes de la clase hasta 2 días después del inicio. Corregir una marca queda en la auditoría.
- **Penalización por no-show (F5-03):** un trigger crea la penalización del día de la clase cuando una reserva pasa a no-show; mientras dure, `reservar_clase()` rechaza con `penalizado`. Si la marca se corrige, la penalización se borra, salvo que el admin ya la hubiera levantado: esa queda en el historial. Nadie escribe `penalizaciones` directo.
- **No-show automático (F5-02, F5-12):** `privado.marcar_no_shows()` solo la corre `pg_cron`; ningún usuario la ejecuta. Si nadie del staff marcó a nadie en la clase, las reservas sin marcar quedan como `asistio` y sin penalización; si marcó a alguien, las sin marcar pasan a `no_show`. El plazo lo cambia el admin en `gyms.configuracion` (la base valida de 1 a 24 horas), y el staff corrige con `marcar_asistencia()`.
- **Levantar una penalización (F5-04):** solo el admin del gym, con `levantar_penalizacion(penalizacion, motivo)`. El motivo es obligatorio. No se borra: guarda quién, cuándo y por qué, y queda en la auditoría. Además quita la reserva de la falta (pasa a `cancelada`): deja de contar como la clase del día y de la semana, la clase del paquete vuelve y el atleta puede reservar otra, también ese mismo día (decisión del dueño del gym, 2026-12-29).
- **Lista de espera (F5-06):** el atleta se une solo a sí mismo con `unirse_lista_espera()`. El atleta no ve quién más espera, solo cuántos son y su lugar (`lista_espera_sesiones()`); el staff ve la lista completa en los inscritos.
- **Promoción (F5-07):** `privado.promover_lista()` solo la corren los triggers; ningún usuario la ejecuta. Aplica las reglas del atleta promovido, no las de quien soltó el lugar.
- **Alertas de salud en el pase de lista (F5-11):** `alertas_sesion(sesion)` da al staff la alerta que cada atleta escribió para el coach (`alerta_coach`) y si su ficha tiene lesiones o condiciones, sin mostrarlas. Solo de los atletas que la regla de F3-09 le deja ver. No se audita: la ficha completa sigue siendo `leer_ficha_salud()`, que sí.
- **Atletas que dejaron de venir (F6-03):** `atletas_sin_venir(gym, días)` la usa el staff (coach y admin). Da los atletas activos con plan vigente (no los congelados) sin asistir en esos días (de 7 a 90), contados desde su última asistencia o, si nunca vinieron, desde que crearon la cuenta. Solo nombre, fechas y la próxima reserva; nada de salud ni pagos.
- **Resumen del mes (F6-01):** `resumen_mes(gym, mes)` es solo del admin, porque incluye los ingresos. Solo cuenta (clases dadas, ocupación por tipo y hora, asistencias, no-show, ingresos aprobados por moneda, planes); no devuelve datos de ninguna persona.
- **Retención por cohorte (F6-10):** `retencion_cohortes(gym, meses)` es solo del admin. Agrupa a los atletas por el mes de su primera membresía (sin canceladas ni pases de visita) y cuenta cuántos siguen con plan cada mes. Solo devuelve cuentas, nunca quiénes son.
- **Reservar a nombre de un atleta:** la misma función `reservar_clase` recibe el atleta como parámetro. Si quien llama no es ese atleta, la función exige que sea coach o admin del gym, y aplica todas las reglas al atleta, no a quien llama. La reserva queda con origen `coach` y en la auditoría.
- **Con quién entreno (F3-07):** en el calendario, el atleta ve las fotos de los inscritos de cualquier clase de su gym (decisión del dueño del gym del 2026-12-29) y, al tocarlas, la lista. Lo hace con `inscritos_sesiones(gym, desde, hasta)`, que devuelve solo el nombre, la inicial del apellido y la ruta de la foto de quienes ocupan un lugar (no la lista de espera), nunca el teléfono, la ficha de salud ni el plan. No se abre la tabla `miembros` a los atletas.

### WOD

| Tabla | Atleta | Coach | Admin |
|---|---|---|---|
| `wods`, `wod_movimientos` | L, hoy y días anteriores | L, C, E (incluye fechas futuras) | L, C, E, B |
| `movimientos` | L | L, C, E | L, C, E, B |
| `ciclos_programacion` | — | L, C, E | L, C, E, B |
| `equipos` | — | L | L, C, E, B |

- **Movimientos (F4-06):** todos los miembros del gym leen el catálogo; coach y admin lo amplían y editan, solo el admin borra. Los movimientos de un WOD se leen con la misma regla que su WOD: si el atleta todavía no puede ver el WOD, tampoco sus movimientos. Los cambia el staff con `guardar_movimientos_wod()`, que corre con los permisos de quien llama.
- **Biblioteca y ciclos (F4-07):** los WOD de la biblioteca (sin fecha) y los ciclos son solo del staff; el atleta ve el WOD cuando ya está en un día que llegó. `copiar_wod()` corre con los permisos de quien llama y exige ser staff del gym del WOD.
- **Equipamiento (F4-09):** el coach lo lee para programar con lo que hay; solo el admin lo cambia. El atleta no lo ve. La unidad de los pesos del box vive en `gyms.configuracion.unidad_peso` (`kg` o `lb`), que solo el admin edita.
- **Programa personal (F4-10):** un WOD con `miembro_id` solo lo lee ese atleta (y el staff), con la misma regla de fecha. Otro atleta no lo ve ni pidiéndolo por id, ni anota resultados en él: `guardar_resultado()` lo revisa. `atletas_con_programa()` (solo staff) dice quién tiene, un día, una membresía vigente con un plan que incluye programa personal.
- **La regla del WOD es una política de RLS:** `fecha <= privado.hoy(gym_id)` para quien no es staff. Un WOD de mañana no aparece ni con una consulta directa a la API. También lo ve el atleta con la cuenta pendiente (F4-03). El coach y el admin crean y editan WODs directo en la tabla (RLS); solo el admin los borra.

### Comunicación

| Tabla | Atleta | Coach | Admin |
|---|---|---|---|
| `anuncios` | L (vigentes) | L (vigentes) | L (todos), C y B por función |
| `notificaciones` | L propio | — | L |
| `preferencias_notificacion`, `suscripciones_push` | L, C, E, B propio | igual, lo propio | igual, lo propio |
| `invitados` | — | L | L |

- **Anuncios (F6-08):** solo el admin publica (`publicar_anuncio()`) y quita (`quitar_anuncio()`); las dos quedan en la auditoría y nadie escribe la tabla directo. Atletas y coaches, también con la cuenta pendiente, leen solo los vigentes (sin último día o con el último día desde hoy, en la zona del gym); el admin lee también los vencidos. Ocultar un anuncio es solo en ese celular (`localStorage`), no toca la base.
- **Las notificaciones solo las crean las funciones del sistema**, nunca un usuario directamente.
- **Invitados a una clase de prueba (F6-11):** no hay formulario público (decisión del dueño del gym, 2026-12-30): el interesado escribe por WhatsApp y el staff lo agrega con `agregar_invitado()`. Solo el staff ve la tabla; nadie la escribe directo. `quitar_invitado()` y `marcar_invitado()` son del staff, y las tres quedan en la auditoría. El invitado ocupa un lugar del cupo (`privado.ocupados()`, que también usan reservar, la lista de espera y `cupos_sesiones`); el atleta solo ve que el lugar está ocupado, nunca quién es. Si no viene, no hay penalización.

### Resultados y muro

| Tabla | Atleta | Coach | Admin |
|---|---|---|---|
| `resultados` | L propio; C, E, B propio por función | L de su gym | L de su gym; B por función |
| `records_personales` | L propio; C, E, B propio por función | L de su gym | L de su gym |
| `metas` | L propio; C, E, B propio por función | L de su gym | L de su gym |
| `publicaciones` | L (no ocultas, por `muro()`) | L (también ocultas); C; B propio | L; C; B; ocultar y mostrar |
| `reacciones` | L (cuentas); C, B la propia | L (cuentas); C, B la propia | L (cuentas); C, B la propia |
| `notas_coach` | — | L; C; E, B las propias (por función) | L, C, E, B |

- **Resultados (F7-01 a F7-03):** nadie escribe la tabla directo. El atleta guarda o corrige el suyo con `guardar_resultado()` (uno por WOD, solo de WOD de hoy o anteriores) y lo borra con `borrar_resultado()`; el admin también puede borrar uno de su gym, y eso queda en la auditoría. Coach y admin leen los resultados de su gym; un atleta nunca lee los de otro. Entran en "descargar mis datos" y se borran al aprobar la eliminación de la cuenta. F7-05 y F7-12: el staff ve los resultados en Clases → Resultados, por día y por cada WOD, ordenados como en la pizarra (Rx primero). No hizo falta cambiar la base: es la misma lectura.
- **Récords personales (F7-04):** nadie escribe la tabla directo. El atleta anota, corrige y borra sus marcas con `guardar_marca()` y `borrar_marca()` (la unidad tiene que corresponder al movimiento; la fecha, hasta hoy). Coach y admin las leen. Entran en "descargar mis datos" y se borran al aprobar la eliminación de la cuenta.
- **Constancia (F7-10):** el atleta fija su meta con `fijar_meta()` y ve su racha y las clases del mes con `mi_constancia()`, solo de sí mismo. La meta entra en "descargar mis datos" y se borra con la cuenta.
- **Notas del coach (F7-11):** solo coach y admin las leen. Las escriben con `guardar_nota_coach()`; quien la escribió o el admin la corrige o la borra (`borrar_nota_coach()`). El atleta nunca las ve y no van en "descargar mis datos" (pendiente de la revisión legal); se borran al aprobar la eliminación de la cuenta.
- **Muro (F7-06 a F7-08):** nadie lee ni escribe `publicaciones` ni `reacciones` directo. Todos los miembros leen con `muro()`, que arma cada publicación con lo justo: autor, texto y, en un resultado destacado, el nombre del atleta, el WOD y su resultado, nunca sus notas. Lo oculto solo lo ve el staff. Coach y admin publican con `publicar_en_muro()`; quien publicó o el admin borra (`borrar_publicacion()`); solo el admin oculta o muestra (`ocultar_publicacion()`, en la auditoría). Cada miembro tiene una reacción por publicación (`reaccionar()`). Sin imágenes por ahora.
- **Publicar un resultado** exige el consentimiento `publicar_resultados` vigente del atleta: `publicar_en_muro()` lo comprueba y `muro()` no muestra un resultado sin permiso vigente. Retirarlo (`revocar_consentimiento()`) borra del muro sus resultados publicados. Las reacciones van en "descargar mis datos" y se borran con la cuenta.

### Auditoría

| Tabla | Atleta | Coach | Admin |
|---|---|---|---|
| `auditoria` | — | — | L |

Nadie puede editar ni borrar la auditoría, tampoco el admin. Solo escriben en ella los triggers y las funciones del sistema.

## Archivos (Supabase Storage)

Los tres buckets son privados. `fotos-perfil` existe desde F1-05 y `comprobantes` desde F2-05; `muro` llega con su ticket. Los archivos se muestran con URLs firmadas que vencen en minutos. La ruta de cada archivo empieza con el gym, y las políticas de Storage la usan igual que `gym_id` en las tablas.

| Bucket | Ruta | Quién sube | Quién ve | Límite |
|---|---|---|---|---|
| `fotos-perfil` | `{gym_id}/{miembro_id}/...` | El propio atleta (también la cambia y la borra); el admin puede borrarla | Miembros del gym | JPEG, PNG o WebP, 1 MB |
| `comprobantes` | `{gym_id}/{miembro_id}/...` | El propio atleta; nadie lo cambia ni lo borra, queda como prueba del pago | El atleta y el admin | JPEG, PNG o WebP, 2 MB (la app lo reduce a 1600 px en JPEG, F2-06) |
| `muro` | `{gym_id}/...` | Coach y admin | Miembros del gym | Imagen, 2 MB |

- Las políticas leen el gym y el miembro de la ruta con `privado.uuid_o_nulo()`: una ruta con otro formato no da acceso, en vez de romper la consulta.
- `miembros.foto_path` solo puede apuntar a la carpeta del propio miembro (restricción `miembros_foto_path_propia`): nadie pone como suya la foto de otra persona.
- La app recorta la foto en el navegador a 512 × 512 px en JPEG (unos 50 KB) y la sube con un nombre nuevo cada vez; después borra la anterior.

## Cómo se prueba (F0-12 y F1-10)

Cada política tiene pruebas de pgTAP que corren en CI. Cada prueba arma dos gyms con un atleta, un coach y un admin cada uno, y verifica que:

- cada rol ve y cambia **solo** lo que dice esta matriz;
- nadie del gym A ve **nada** del gym B, ni con consultas directas;
- `anon` no lee ninguna tabla.

Además, `supabase/tests/110_matriz_acceso.test.sql` revisa la matriz completa de una vez:

- **Estructura:** toda función `security definer` fija su `search_path`; `anon` solo ejecuta `gym_publico`, `codigo_registro_valido` e `invitacion_publica`, y no tiene ningún permiso sobre tablas ni sobre el esquema `privado`; `authenticated` solo tiene los permisos de tabla de la matriz (el resto es por columna o por función); nadie cambia `roles` ni `estado` con un `update` directo; ningún bucket es público.
- **Por persona:** con datos en todas las tablas del gym A, cuenta cuántas filas ve cada persona (atleta, coach, admin, cuenta inactiva, los tres roles del gym B y una sesión sin gym). Recorre todas las tablas de `public` que tienen `gym_id`, así que una tabla nueva entra sola: si se crea sin políticas correctas, esta prueba falla.

Un PR que agrega una tabla sin sus pruebas de acceso no cumple la definición de terminado del plan.

## Decisiones tomadas

Las tomó el dueño del gym el 2026-12-28.

1. **El coach ve todas las clases del gym** (decisión del dueño del gym del 2026-12-29, F3-09): quién va a cada una, tenga o no coach asignado, porque los coaches se cubren entre sí. Los datos sensibles (ficha de salud y contactos de emergencia) los ve solo de quien tiene una reserva en cualquier clase del gym desde ayer hasta 7 días adelante. Las reservas y las penalizaciones las ve todas.
2. **El coach ve si la membresía de un atleta está vigente,** sin montos ni pagos. Los pagos los ve solo el admin.
3. **Los atletas ven con quién van a entrenar:** el nombre, la inicial del apellido y la foto de los inscritos en la clase que seleccionan. La política de privacidad (F8-06) debe mencionarlo.
