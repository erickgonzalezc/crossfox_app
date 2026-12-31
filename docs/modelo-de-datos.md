# Modelo de datos (F0-06)

Diseño completo de las tablas para las fases 1 a 7 del plan. Este documento **no crea nada en la base**: cada fase crea sus tablas con su propia migración, cuando llegue su turno.

Estado: **decisiones tomadas el 2026-12-28 (ver la última sección), pendiente de aprobación final.**

## Convenciones

Aplican a todas las tablas.

- **`gym_id` en todas las tablas.** La única excepción es `gyms`, que es la tabla del gym. La tabla `auth.users` la maneja Supabase.
- **Llaves foráneas compuestas** `(gym_id, x_id)`. Cada tabla tiene `unique (gym_id, id)` y las referencias apuntan a ese par. Así la base garantiza que una reserva, un pago o un resultado nunca apunten a datos de otro gym, aunque el código tenga un error.
- **Identificadores** `uuid` con `gen_random_uuid()`. La bitácora de auditoría usa `bigint` porque crece mucho.
- **Fechas y horas** en `timestamptz`. Las fechas de calendario (día de un WOD, de un feriado o de una penalización) en `date`, calculadas con la hora de Costa Rica.
- **Columnas de control**: `creado_en` y `actualizado_en` (`timestamptz`, con `now()` por defecto).
- **Estados y tipos** como `text` con `check`, no como `enum` de Postgres, porque se pueden ampliar sin migraciones complicadas.
- **Dinero** en `numeric(12,2)` con columna `moneda` (`CRC` por defecto). Nunca en `float`.
- **No se borran registros con valor de negocio** (pagos, membresías, reservas, auditoría): se marcan con un estado, como `activo = false` o `cancelada`.
- **Archivos** (fotos de perfil, comprobantes, imágenes del muro): la tabla guarda solo la ruta (`*_path`) dentro de un bucket privado de Supabase Storage. Nunca guarda una URL pública.
- **Nombres en español** y en `snake_case`, igual que las funciones del plan (`reservar_clase`, `cancelar_reserva`).

## Vista general

| Dominio | Tablas | Fase |
|---|---|---|
| Gym y personas | `gyms`, `miembros`, `invitaciones`, `fichas_salud`, `contactos_emergencia`, `consentimientos`, `solicitudes_datos` | 1 |
| Planes y pagos | `planes`, `planes_tipos_clase`, `membresias`, `congelamientos`, `pagos` | 2 |
| Clases y reservas | `tipos_clase`, `plantillas_clase`, `sesiones`, `feriados`, `reservas`, `reservas_recurrentes`, `penalizaciones` | 3 y 5 |
| WOD | `movimientos`, `ciclos_programacion`, `wods`, `wod_movimientos`, `equipos` | 4 |
| Comunicación | `anuncios`, `notificaciones`, `preferencias_notificacion`, `suscripciones_push`, `invitados` | 6 |
| Resultados y muro | `resultados`, `records_personales`, `metas`, `publicaciones`, `reacciones`, `notas_coach` | 7 |
| Transversal | `auditoria` | 1 |

En total son 35 tablas.

## 1. Gym y personas

```mermaid
erDiagram
    gyms ||--o{ miembros : "tiene"
    gyms ||--o{ invitaciones : "emite"
    miembros ||--o| fichas_salud : "tiene"
    miembros ||--o{ contactos_emergencia : "tiene"
    miembros ||--o{ consentimientos : "acepta"
    miembros ||--o{ solicitudes_datos : "pide"

    gyms {
        uuid id PK
        text nombre
        text slug UK "va en la URL (F0-14)"
        text zona_horaria "America/Costa_Rica"
        text moneda "CRC"
        text acento "color del gym, #RRGGBB (docs/diseno.md)"
        text logo_path
        text codigo_registro UK "F1-11, rotable"
        timestamptz codigo_rotado_en
        jsonb configuracion "corte 15 min, apertura del sábado, etc."
    }
    miembros {
        uuid id PK
        uuid gym_id FK
        uuid usuario_id FK "auth.users"
        text_array roles "admin, coach, atleta: uno o varios"
        text estado "pendiente | activo | inactivo"
        text nombre
        text apellidos
        text telefono
        date fecha_nacimiento
        text foto_path
        timestamptz perfil_completo_en "F1-14"
    }
    invitaciones {
        uuid id PK
        uuid gym_id FK
        text correo
        text rol
        text token_hash
        timestamptz expira_en
        timestamptz aceptada_en
        uuid creada_por FK
    }
    fichas_salud {
        uuid miembro_id PK
        uuid gym_id FK
        text condiciones
        text lesiones
        text alergias
        text medicamentos
        text alerta_coach "resumen visible en el pase de lista (F5-11)"
    }
    contactos_emergencia {
        uuid id PK
        uuid gym_id FK
        uuid miembro_id FK
        text nombre
        text parentesco
        text telefono
    }
    consentimientos {
        uuid id PK
        uuid gym_id FK
        uuid miembro_id FK
        text tipo "descargo | datos_salud | publicar_resultados | terminos"
        text version_documento
        timestamptz aceptado_en
        timestamptz revocado_en
    }
    solicitudes_datos {
        uuid id PK
        uuid gym_id FK
        uuid miembro_id FK
        text tipo "exportar | eliminar"
        text estado
        timestamptz resuelta_en
    }
```

- **`miembros` es la persona dentro de un gym.** Une la cuenta de Supabase (`auth.users`) con un gym, un rol y sus datos de perfil. Tiene `unique (gym_id, usuario_id)`. Si en el futuro una persona entrena en dos gyms (F9-02), tiene una fila por gym y cada gym administra sus propios datos, como pide la Ley 8968.
- **`fichas_salud` va en una tabla aparte** de `miembros`, para aplicarle una política de RLS más estricta: solo la ven el atleta, los coaches de sus clases y el admin.
- **Contacto de emergencia obligatorio (F1-07):** se valida al marcar `perfil_completo_en`, no con una restricción de la tabla.
- **Una persona puede tener varios roles en el mismo gym.** Por ejemplo, un coach que también entrena tiene `roles = {coach, atleta}`. La columna exige al menos un rol válido, y las políticas de RLS preguntan si el miembro *tiene* un rol, no si es *el* rol.
- **Estado `pendiente` (F1-12):** una cuenta nueva no puede reservar hasta que el admin asigne un plan o apruebe su primer pago.
- **`consentimientos`** guarda cada aceptación con fecha y versión del texto. Así sirve para el descargo (F1-08), el uso de datos de salud y el permiso para publicar resultados en el muro (F7-06). Revocar un consentimiento no borra el registro: le pone fecha a `revocado_en`.
- **El token de `invitaciones`** se guarda como hash, nunca en texto plano.

## 2. Planes, membresías y pagos

```mermaid
erDiagram
    planes ||--o{ planes_tipos_clase : "permite"
    tipos_clase ||--o{ planes_tipos_clase : ""
    planes ||--o{ membresias : "se asigna en"
    miembros ||--o{ membresias : "tiene"
    membresias ||--o{ congelamientos : "pausa"
    miembros ||--o{ pagos : "reporta"
    pagos }o--o| membresias : "activa o extiende"

    planes {
        uuid id PK
        uuid gym_id FK
        text nombre
        text descripcion
        numeric precio
        text moneda "CRC | USD"
        text tipo_limite "ilimitado | por_semana | paquete"
        int clases_por_semana "si es por_semana"
        int clases_paquete "si es paquete"
        int vigencia
        text vigencia_unidad "meses | dias"
        boolean es_pase "drop-in o clase suelta"
        boolean programa_personal "F4-10: WOD propio por atleta"
        bool activo
    }
    planes_tipos_clase {
        uuid gym_id FK
        uuid plan_id PK
        uuid tipo_clase_id PK
    }
    membresias {
        uuid id PK
        uuid gym_id FK
        uuid miembro_id FK
        uuid plan_id FK
        text plan_nombre "copia congelada (F2-10)"
        numeric precio "copia congelada"
        text tipo_limite "copia congelada"
        int clases_por_semana "copia congelada"
        int clases_paquete "copia congelada"
        uuid_array tipos_clase_ids "copia congelada"
        date inicio
        smallint dia_corte "solo en meses"
        date fin "se extiende con congelamientos"
        int clases_restantes "solo paquetes"
        text estado "vigente | cancelada"
        timestamptz cancelada_en
        uuid asignada_por FK
    }
    congelamientos {
        uuid id PK
        uuid gym_id FK
        uuid membresia_id FK
        uuid miembro_id FK
        date inicio
        int dias "1 a 180"
        date fin "calculada: inicio + dias - 1"
        text motivo "vacaciones | lesion"
        text nota
        uuid creado_por FK
        timestamptz anulado_en
    }
    pagos {
        uuid id PK
        uuid gym_id FK
        uuid miembro_id FK
        uuid plan_id FK
        uuid membresia_id FK "se llena al aprobar"
        numeric monto
        text moneda
        date fecha_pago
        text metodo "sinpe | transferencia | efectivo | tarjeta"
        text comprobante_path "bucket privado (F2-15)"
        text estado "pendiente | aprobado | rechazado"
        text motivo_rechazo
        uuid registrado_por FK "el atleta, o el admin si fue en efectivo"
        uuid revisado_por FK
        timestamptz revisado_en
        int numero_recibo "consecutivo por gym (F2-14)"
    }
```

- **Planes (F2-01):** cada `tipo_limite` lleva su número y solo el suyo: `por_semana` exige `clases_por_semana` y `paquete` exige `clases_paquete`; `ilimitado` no lleva ninguno. Dos planes activos del mismo gym no pueden llamarse igual. Un plan no se borra: se desactiva, y deja de verlo el atleta. Crear y editar un plan queda en la auditoría.
- **Tipos de clase permitidos:** un plan sin filas en `planes_tipos_clase` permite todos los tipos. La tabla `tipos_clase` se creó en F2-01, antes que el resto de la sección 3, porque los planes la necesitan.
- **Versionado de planes (F2-10):** la membresía copia las condiciones del plan al momento de asignarlo. Si después el admin cambia el precio o el límite del plan, las membresías activas no se afectan. Por eso no hace falta guardar versiones de `planes`.
- **Una sola membresía vigente por atleta (F2-03):** lo garantiza una restricción de exclusión sobre el rango `[inicio, fin]` (extensión `btree_gist`). Dos membresías del mismo atleta no pueden traslaparse en fechas. Una cancelada no cuenta, y una renovación puede empezar el día después de que termina la actual.
- **La copia del plan la hace la base (F2-03):** un trigger llena `plan_nombre`, `precio`, `moneda`, el límite y `tipos_clase_ids` desde el plan, sin importar lo que traiga la fila, y calcula `fin` con la vigencia si no viene. Rechaza un plan desactivado (F2-02) o de otro gym. Después, esas columnas ya no se pueden cambiar; solo `fin`, `clases_restantes` y el estado.
- **Vigencia en meses (decidido el 2026-12-29):** los planes se miden en meses; los días quedan para la clase suelta y el pase de visitante. Cada membresía en meses guarda un `dia_corte` y vence ese día del mes que toca: si empieza el 29 de diciembre, el corte es el 28 y vence el 28 de enero. Una renovación sin huecos hereda el corte, así el 28 se mantiene después de febrero. Si empieza el día 1, el corte es el último día del mes. En un mes sin ese día, vence el último día del mes.
- **Renovación (F2-04, decidido el 2026-12-28):** si se paga o asigna antes de que venza, la nueva membresía empieza el día después del fin. Si se paga tarde, lo decide `gyms.configuracion.renovacion`: `continua` (por defecto, sigue desde el vencimiento) o `desde_pago` (empieza el día del pago). El admin puede elegir otra fecha. El día del fin todavía se reserva; desde el siguiente, no, hasta que haya una membresía nueva. La cuenta sigue activa para que el atleta pueda reportar su pago.
- **Estado activa / por vencer / congelada / vencida / sin plan (F2-08):** no se guarda. Lo calcula `estado_membresias()` con `fin`, la fecha de hoy del gym y los congelamientos, así cambia solo al llegar la fecha, sin tareas programadas. "Por vencer" es cuando quedan `gyms.configuracion.aviso_vencimiento_dias` días o menos (1 a 14, por defecto 3, contando el día que vence) y no hay una renovación ya pagada.
- **Congelamiento (F2-12):** el admin congela una membresía vigente por vacaciones o lesión con `congelar_membresia()`. Los días congelados se suman al `fin`, y las renovaciones ya pagadas se corren los mismos días, así no se traslapan. Cada atleta tiene un tope de días al año calendario (por la fecha de inicio del congelamiento) en `gyms.configuracion.congelamiento_max_dias` (0 a 180, por defecto 30). Dos congelamientos del mismo atleta no se cruzan. Un congelamiento que todavía no empieza se anula con `anular_congelamiento()`, que devuelve las fechas; uno en curso o pasado ya no. Mientras está congelada, el atleta no puede reservar.
- **Personal coach, programas especiales, drop-in y clase suelta (F2-04, F2-13)** son planes como cualquier otro. Por ejemplo, la clase suelta es un `paquete` de 1 clase con vigencia de 1 día, y el personal coach es un plan que solo permite el tipo de clase "Personal". No necesitan tablas propias.
- **Pases (F2-13):** el drop-in y la clase suelta llevan `es_pase`, que exige un `paquete` en días y no cambia después de crear el plan. Un pase empieza el día del pago, o el día después de la membresía vigente para no traslaparse; nunca "sigue desde el vencimiento". Con la regla `continua`, una mensualidad pagada tarde sigue desde la última mensualidad, no desde el último pase, y si solo hubo pases empieza el día del pago. Un pase no se avisa "por vencer". El visitante entra con el código del gym como cualquier atleta (perfil, ficha de salud y consentimientos), paga, y al aprobarse el pago su cuenta se activa; la reserva (fase 3) descuenta la clase.
- **Reportar un pago (F2-05):** el atleta tiene a lo sumo un pago pendiente (índice único parcial). Un reporte siempre trae comprobante en la carpeta del atleta; el efectivo no lleva comprobante, lo registra el admin y queda aprobado con su membresía.
- **Aprobar un pago (F2-07)** es una función de base de datos: crea o extiende la membresía y registra la acción en la auditoría, todo en una sola transacción. **La clave de idempotencia es el propio pago (F2-11):** `aprobar_pago()` bloquea su fila y, si ya estaba aprobado, devuelve la misma membresía. Dos clics, o dos pestañas a la vez, no la extienden dos veces, así que no hace falta una columna aparte.

## 3. Clases, sesiones y reservas

```mermaid
erDiagram
    tipos_clase ||--o{ plantillas_clase : "define"
    plantillas_clase ||--o{ sesiones : "genera"
    sesiones ||--o{ reservas : "recibe"
    miembros ||--o{ reservas : "hace"
    membresias ||--o{ reservas : "consume"
    miembros ||--o{ reservas_recurrentes : "programa"
    plantillas_clase ||--o{ reservas_recurrentes : ""
    reservas ||--o| penalizaciones : "no-show genera"
    gyms ||--o{ feriados : "cierra"

    tipos_clase {
        uuid id PK
        uuid gym_id FK
        text nombre "CrossFit, Halterofilia, Open Gym, Personal"
        text color
        bool activo
    }
    plantillas_clase {
        uuid id PK
        uuid gym_id FK
        uuid tipo_clase_id FK
        uuid coach_id FK "miembros; null = sin coach"
        int dia_semana "1 lunes a 7 domingo"
        time hora_inicio
        int duracion_min
        int cupo
        date vigente_desde
        date vigente_hasta
        bool activa
    }
    sesiones {
        uuid id PK
        uuid gym_id FK
        uuid plantilla_id FK "null si es puntual"
        uuid tipo_clase_id FK
        uuid coach_id FK
        date fecha_local "día en hora del gym"
        timestamptz inicia_en
        timestamptz termina_en
        int cupo
        text estado "programada | cancelada"
        text motivo_cancelacion
        timestamptz cancelada_en
        uuid cancelada_por FK
        bool modificada "cambiada a mano: el horario no la toca"
        text token_checkin "QR de la caja (F5-09)"
    }
    feriados {
        uuid id PK
        uuid gym_id FK
        date fecha "una por día"
        text nombre
        uuid creado_por FK
    }
    reservas {
        uuid id PK
        uuid gym_id FK
        uuid sesion_id FK
        uuid miembro_id FK
        uuid membresia_id FK
        date fecha_local "dia de la sesión en hora de Costa Rica"
        text estado "reservada | en_espera | cancelada | asistio | no_show"
        text origen "atleta | coach | recurrente | lista_espera"
        uuid reservada_por FK "el atleta, un coach o el admin"
        timestamptz en_espera_desde "orden de la lista"
        timestamptz cancelada_en
        uuid cancelada_por FK
        timestamptz checkin_en
        uuid asistencia_marcada_por FK
    }
    reservas_recurrentes {
        uuid id PK
        uuid gym_id FK
        uuid miembro_id FK
        uuid plantilla_id FK
        bool activa
    }
    penalizaciones {
        uuid id PK
        uuid gym_id FK
        uuid miembro_id FK
        uuid reserva_id FK
        date fecha "día bloqueado"
        timestamptz levantada_en
        uuid levantada_por FK
        text motivo_levantamiento
    }
```

- **Plantillas (F3-01):** cada una es una clase que se repite cada semana. La misma clase (día, hora y tipo) no puede estar dos veces en fechas que se cruzan; para cambiar el horario desde una fecha, la plantilla vieja recibe `vigente_hasta` y la nueva empieza el día siguiente. El coach tiene que ser coach o admin activo del gym, y el tipo de clase tiene que estar activo; se revisa solo cuando cambian. Cambiar una plantilla afecta las sesiones que se generen después, no las ya creadas (F3-03). Un coach puede tener dos clases a la misma hora, por ejemplo una clase y el Open Gym. No se borran: se desactivan. Crear y editar queda en la auditoría.
- **Las sesiones se generan desde las plantillas (F3-02)** con una tarea de `pg_cron` que corre todos los días a las 00:05 de Costa Rica y deja creadas las de los próximos 14 días. La restricción `unique (plantilla_id, inicia_en)` permite que la tarea corra varias veces sin duplicar sesiones. Al crear o cambiar una plantilla, un trigger rehace en el momento sus sesiones futuras; las que ya empezaron quedan como historial. Una sesión con reservas no se borra al cambiar la plantilla (F3-04): si su nuevo horario sigue en la plantilla se cambia en su lugar; si no, se cancela con el motivo "La clase salió del horario" y se devuelven las clases.
- **Cambios puntuales (F3-03):** el admin cambia la hora (del mismo día), la duración, el tipo, el coach o el cupo de una sesión, la cancela con un motivo que ven los atletas, la reactiva, o crea una sesión especial sin plantilla (hasta 90 días adelante). El coach puede cambiar quién da una clase, para cubrirla. Solo se cambian sesiones que no han empezado. Una sesión cambiada o cancelada queda `modificada`: al cambiar la plantilla no se borra ni se crea otra para esa fecha. Todo queda en la auditoría. `cancelar_sesion()` también cancela sus reservas y devuelve las clases del paquete (F3-04); avisar a los atletas llega en la fase 6. El cupo no puede bajar de las reservas que ya tiene la sesión.
- **Feriados (F3-11):** `registrar_feriado()` cancela en un paso las sesiones del día que no han empezado (también las especiales), con el nombre del feriado como motivo, y guarda en cada una qué feriado la canceló (`sesiones.feriado_id`). La generación se salta las fechas de `feriados`, así un feriado se puede registrar con meses de anticipación. `quitar_feriado()` reactiva las que él canceló y crea las del horario que faltaban. Un día tiene un solo feriado; no se registran en el pasado. Ese día se puede dar una clase con una sesión especial.
- **Reservar (F3-04):** `reservar_clase(sesion, miembro?)` revisa, en este orden: cuenta activa, perfil completo, sesión no cancelada, corte, ventana, que no esté ya reservada, membresía vigente ese día, que no esté congelada, que el plan permita el tipo, penalización, una por día, límite semanal (lunes a domingo), saldo del paquete y cupo. Cada regla que falla responde con `P0001` y un código en el `hint` para que la app muestre el mensaje. Una reserva cancelada se reactiva en la misma fila.
- **Cancelar (F3-05):** `cancelar_reserva(reserva)` cancela hasta el corte (15 minutos antes); después se rechaza, porque no llegar es un no-show (fase 5). Un lugar en la lista de espera se suelta hasta que empiece la clase. Si al reservar se descontó una clase del paquete, vuelve. Cancelar dos veces no falla, y una reserva con asistencia o no-show no se cancela. Bloquea la sesión antes que la reserva, en el mismo orden que `reservar_clase`.
- **Ventana de reserva:** se reserva hasta el domingo de esta semana; desde el sábado a la hora de apertura se abre también la semana siguiente. La hora es siempre la del servidor en la zona del gym, nunca la del celular. Las pruebas de F3-10 cubren los bordes en que el día de Costa Rica y el de UTC no coinciden: el viernes a las 23:59 (ya sábado en UTC), la apertura del sábado al minuto, una clase del sábado a las 23:00 (ya domingo en UTC) para "una por día" y para la semana de lunes a domingo. `reservar_clase` y `cancelar_reserva` no reciben ninguna hora de la app.
- **Reglas configurables en `gyms.configuracion`:** `corte_reserva_min` (0 a 120, 15 por defecto) y `apertura_semana_hora` (0 a 23, 0 = medianoche del sábado). Las decidió el dueño del gym el 2026-12-29, junto con la semana de lunes a domingo y una clase por día para todos los tipos.
- **Lugares por sesión:** `cupos_sesiones(gym, desde, hasta)` devuelve cuántos lugares están ocupados en cada sesión y si una es mía, para rangos de hasta 31 días.
- **Cupos en vivo (F3-08):** un trigger en `reservas` (al crear, borrar o cambiar el estado) y en `sesiones` (estado, cupo, hora o tipo) manda con `realtime.send()` un aviso al canal privado `cupos:<gym_id>`, con solo el id de la sesión. La app vuelve a pedir `cupos_sesiones()`. Si la transacción se deshace, el aviso no sale.
- **Vista del coach (F3-09):** en Clases, cualquier coach o el admin abre una clase y ve quién va (y la lista de espera), y reserva o cancela a nombre de un atleta con `reservar_clase` y `cancelar_reserva`, con las reglas del atleta. La lista se actualiza en vivo (F3-08).
- **Penalizaciones:** la tabla existe desde F3-04 para que `reservar_clase` la consulte; las crea y las levanta la fase 5.
- **Una clase por día (regla del plan):** además de validarse en `reservar_clase`, la garantiza un índice único parcial sobre `(miembro_id, fecha_local)` para los estados `reservada`, `asistio` y `no_show`. Ni un error en el código ni dos solicitudes al mismo tiempo pueden crear dos reservas el mismo día.
- **La lista de espera vive en `reservas`** con estado `en_espera`, en orden de `en_espera_desde`. Al promover a alguien solo cambia su estado, sin mover filas entre tablas. Tiene `unique (sesion_id, miembro_id)`.
- **Cupo sin sobreventa (F3-06):** `reservar_clase` bloquea la fila de la sesión (`select ... for update`) antes de contar las reservas.
- **Reservar por otro atleta:** un coach o el admin puede reservar o cancelar a nombre de un atleta, por ejemplo cuando el atleta le pide por mensaje que le aparte un horario. Se usa la misma función `reservar_clase`, con las mismas reglas: plan activo, una clase por día, corte de 15 minutos, cupo y penalización. La reserva guarda quién la hizo (`reservada_por`) y queda en la auditoría.
- **Asistencia y no-show (F5-01, F5-03):** `marcar_asistencia()` pasa la reserva a `asistio` o `no_show` y guarda quién la marcó en `asistencia_marcada_por`. Un no-show crea una penalización por el día de la clase (`fecha` = `fecha_local` de la reserva), una sola por reserva; corregir la marca la borra si nadie la había levantado.
- **No-show automático (F5-02):** una tarea de `pg_cron` corre cada 15 minutos y pasa a `no_show` las reservas que siguen en `reservada` cuando ya pasaron `gyms.configuracion.no_show_auto_horas` horas (1 a 24, por defecto 2) desde el inicio de una clase no cancelada. Solo mira clases de los últimos 2 días. Deja `asistencia_marcada_por` en null, para distinguirlo del que marca el staff, y la penalización la pone el mismo trigger de F5-03.
- **El staff entrena sin plan** (decisión del dueño del gym del 2026-12-29): un coach o un admin reserva sin membresía, sin límites de plan y sin descontar clases de un paquete; su reserva queda con `membresia_id` vacío. Sigue necesitando la cuenta activa y el perfil completo, y respeta el cupo, el corte, la ventana, una clase por día y las penalizaciones.
- **Las clases del paquete** se descuentan de `membresias.clases_restantes` al reservar, en la misma transacción, y `reservas.desconto_clase` lo recuerda. Solo vuelven si el atleta cancela a tiempo o si se cancela la clase, y en los dos casos solo para reservas sin marca de asistencia. **Un no-show consume la clase (F5-05):** ni el pase de lista, ni el no-show automático, ni corregir la marca la devuelven. Solo si el admin levanta la penalización (F5-04), la reserva de la falta se cancela y la clase vuelve.
- **Lista de espera (F5-06):** con la clase llena, `unirse_lista_espera(sesion)` deja la reserva en `en_espera` con `en_espera_desde`, y el orden de llegada da el lugar. Pide las mismas reglas que reservar, para que al liberarse un lugar (F5-07) la reserva pueda pasar, pero no descuenta clases ni ocupa cupo, y no cuenta como la clase del día. Es opcional (decisión del dueño del gym, 2026-12-29): si el atleta reserva otra clase de ese día, `reservar_clase()` lo saca de sus listas de espera de ese día. Se sale con `cancelar_reserva()`. `lista_espera_sesiones()` da cuántos esperan y el lugar propio, sin nombres.
- **Promoción automática (F5-07):** cuando una reserva suelta su lugar (`reservada` → `cancelada`) o el admin sube el cupo, un trigger llama a `privado.promover_lista(sesion)`. Con la sesión bloqueada y mientras haya cupo, recorre la fila por orden de llegada. Quien cumple las reglas (`privado.validar_reserva()`, las mismas de `reservar_clase()`) pasa a `reservada` con `origen = 'lista_espera'`, descuenta su clase si es de paquete y sale de sus otras listas de ese día. Quien ya no puede reservar se salta y sigue en la fila. Solo promueve antes del corte de reservas. Cada promoción queda en la auditoría.
- **Cierre de la lista de espera (F5-08):** la lista cierra con las reservas, en el corte del gym (`corte_reserva_min`, 15 minutos por defecto). Desde ahí nadie entra, nadie pasa a reservado (ni al liberarse un lugar ni al subir el cupo) y nadie toma un lugar libre. Quien se quedó en la lista conserva el estado `en_espera` como historial: no ocupa cupo, no gasta clases y el no-show automático no lo toca. La app muestra "Lista cerrada".
- **Promoción sin choques (F5-10):** reservar, unirse a la lista y promover toman un candado por atleta (`privado.bloquear_atleta`, advisory lock de la transacción) después del de la sesión. La promoción solo lo intenta: si otra operación tiene a esa persona, la salta. Así, dos cancelaciones a la vez, en la misma clase o en dos clases del mismo día, nunca promueven dos veces a la misma persona ni hacen fallar la cancelación. Lo prueba `scripts/prueba-concurrencia.sh` en el CI, con dos conexiones a la vez.

## 4. WOD

```mermaid
erDiagram
    ciclos_programacion ||--o{ wods : "agrupa"
    wods ||--o{ wod_movimientos : "contiene"
    movimientos ||--o{ wod_movimientos : ""
    tipos_clase ||--o{ wods : "para"
    gyms ||--o{ equipos : "tiene"

    movimientos {
        uuid id PK
        uuid gym_id FK
        text nombre "Back squat, Snatch, ..."
        text categoria "halterofilia | fuerza | gimnasticos | cardio | pesas | otro"
        text medida "peso | reps | tiempo | distancia | calorias"
        bool activo
    }
    ciclos_programacion {
        uuid id PK
        uuid gym_id FK
        text nombre
        date inicio "un lunes"
        int semanas "1 a 26"
        text objetivo
    }
    wods {
        uuid id PK
        uuid gym_id FK
        uuid ciclo_id FK
        uuid tipo_clase_id FK "null = aplica a todas"
        uuid miembro_id FK "F4-10: null = el de las clases"
        date fecha "null = biblioteca"
        text titulo
        text calentamiento
        text fuerza_skill
        text formato "amrap | for_time | emom | otro"
        text descripcion
        text rx
        text scaled
        int time_cap_min
        text unidad_peso "kg | lb"
        text notas
        uuid publicado_por FK
    }
    equipos {
        uuid id PK
        uuid gym_id FK
        text categoria "barra | mancuerna | disco | kettlebell | balon | otro"
        text nombre
        numeric peso "opcional"
        text unidad "kg | lb"
        int cantidad
        text notas
        bool activo
    }
    wod_movimientos {
        uuid id PK
        uuid gym_id FK
        uuid wod_id FK
        uuid movimiento_id FK
        text parte "calentamiento | fuerza | wod"
        int orden "1, 2, 3... dentro de la parte"
        text prescripcion "5x5 al 75%, 21-15-9, ..."
    }
```

- **El WOD se oculta con RLS (F4-03),** no en la pantalla. La política solo deja leer al atleta los WOD cuya `fecha` no es posterior al día de hoy en Costa Rica, calculado en el servidor (ver la decisión 2). Un WOD de mañana no se puede leer ni con una consulta directa a la API.
- **Un WOD por día y tipo de clase:** índice único `(gym_id, fecha, tipo_clase_id) nulls not distinct`, así "sin tipo" (para todas las clases) también es uno solo por día (F4-01).
- **Firmado por el servidor:** un trigger pone `creado_por`, `actualizado_por` y las fechas con `privado.mi_miembro()`; lo que mande la app en esas columnas se ignora.
- **Unidad de los pesos (F4-05):** cada WOD dice si sus pesos van en `kg` o `lb` (`unidad_peso`, `kg` por defecto). El editor propone la unidad del box, `gyms.configuracion.unidad_peso` (`kg` o `lb`), que depende del equipo que tenga.
- **Equipamiento del box (F4-09):** `equipos` lista lo que tiene el box (barras de 45 o 35 lb, mancuernas, discos, kettlebells...) con su peso, unidad y cantidad. Cada equipo guarda su propia unidad, porque un box puede tener barras en libras y discos en kilos. Lo que ya no se usa se desactiva.
- **Biblioteca (F4-07):** un WOD sin `fecha` es de la biblioteca. No le toca a ningún día, así que el atleta no lo ve (la política compara la fecha con hoy). El índice de un WOD por día solo cuenta los que tienen fecha. `copiar_wod(wod, fecha, ciclo)` lo copia con sus movimientos a un día, o un WOD con fecha a la biblioteca (`fecha` nula).
- **Ciclos (F4-07):** `ciclos_programacion` es un bloque de varias semanas que empieza un lunes. Los WOD de esas fechas que se crean desde el ciclo llevan su `ciclo_id`; un WOD de la biblioteca nunca lo lleva. Repetir una semana en las siguientes es copiar cada WOD del ciclo 7, 14, 21... días después; un día que ya tiene WOD no se toca. Al borrar el ciclo sus WOD se quedan, sin ciclo.
- **Programa personal (F4-10):** un plan con `programa_personal` (por ejemplo, Strong program) da al atleta su propio WOD de cada día: un WOD con `miembro_id`, con fecha, sin tipo de clase ni ciclo. Convive con el WOD de las clases: el índice de un WOD por día es `(gym_id, fecha, tipo_clase_id, miembro_id) nulls not distinct`. `miembro_id` no se edita, y la copia a otra fecha sigue siendo del mismo atleta (a la biblioteca va sin atleta). La marca del plan se elige al crearlo y no cambia, como `es_pase`. Se exporta con sus datos (hasta hoy) y se borra al aprobar la eliminación de la cuenta.
- **Duplicar o reutilizar (F4-05):** no hay tabla aparte: la app copia los campos de un WOD anterior a uno nuevo, que se guarda como cualquier otro.
- **El catálogo de movimientos es de cada gym (F4-06).** Al crear un gym, un trigger carga el catálogo inicial (54 movimientos: halterofilia, fuerza, gimnásticos, cardio y pesas) con `privado.cargar_movimientos()`, que el staff amplía. El nombre no se repite en un gym, sin importar mayúsculas. `medida` dice cómo se mide cada uno, para los récords personales de la fase 6. Un movimiento que algún WOD usa no se borra: se desactiva.
- **Movimientos del WOD (F4-06):** `wod_movimientos` guarda qué movimientos lleva cada parte (calentamiento, fuerza o el WOD), en orden y con su prescripción ("5x5 al 75%"). El editor los guarda todos juntos con `guardar_movimientos_wod()`, que reemplaza la lista del WOD en una sola transacción. Al borrar el WOD se borran sus movimientos.

## 5. Comunicación

```mermaid
erDiagram
    gyms ||--o{ anuncios : "publica"
    miembros ||--o{ notificaciones : "recibe"
    miembros ||--o{ preferencias_notificacion : "configura"
    miembros ||--o{ suscripciones_push : "registra"
    sesiones ||--o{ invitados : "recibe"

    anuncios {
        uuid id PK
        uuid gym_id FK
        text titulo
        text cuerpo
        timestamptz visible_desde
        timestamptz visible_hasta
        uuid creado_por FK
    }
    notificaciones {
        uuid id PK
        uuid gym_id FK
        uuid miembro_id FK
        text tipo "lista_espera | no_show | por_vencer | pago_aprobado | ..."
        text canal "correo | push"
        jsonb datos
        text estado "pendiente | enviada | fallida"
        timestamptz enviar_despues_de
        timestamptz enviada_en
        text error
    }
    preferencias_notificacion {
        uuid gym_id FK
        uuid miembro_id PK
        text tipo PK
        bool correo
        bool push
    }
    suscripciones_push {
        uuid id PK
        uuid gym_id FK
        uuid miembro_id FK
        text endpoint UK
        text p256dh
        text auth
    }
    invitados {
        uuid id PK
        uuid gym_id FK
        uuid sesion_id FK "clase de prueba"
        text nombre
        text telefono
        text nota
        text estado "reservado | asistio | no_vino | quitado"
    }
```

- **`notificaciones` funciona como una cola.** Las funciones de reserva, pagos y no-show agregan filas, y una tarea programada las envía. Así se puede respetar el límite de 100 correos por día de Resend: si se alcanza, lo pendiente sale al día siguiente, en vez de perderse.

## 6. Resultados y muro

```mermaid
erDiagram
    wods ||--o{ resultados : "se registra en"
    miembros ||--o{ resultados : "registra"
    movimientos ||--o{ records_personales : "mide"
    miembros ||--o{ records_personales : "tiene"
    miembros ||--o{ metas : "define"
    miembros ||--o{ publicaciones : "escribe"
    publicaciones ||--o{ reacciones : "recibe"
    resultados ||--o{ publicaciones : "se destaca en"
    miembros ||--o{ notas_coach : "sobre"

    resultados {
        uuid id PK
        uuid gym_id FK
        uuid miembro_id FK
        uuid wod_id FK
        text escala "rx | scaled"
        int tiempo_seg
        int rondas
        int reps
        numeric peso "en la unidad del WOD"
        text marcador "EMOM u otro"
        text notas
    }
    records_personales {
        uuid id PK
        uuid gym_id FK
        uuid miembro_id FK
        uuid movimiento_id FK
        int repeticiones "solo en peso: 1 = 1RM, 3 = 3RM, ..."
        numeric valor
        text unidad "kg | lb | reps | seg | m | cal"
        date fecha
        text notas
    }
    metas {
        uuid miembro_id PK
        uuid gym_id FK
        int clases_mes "1 a 31; vale hasta que la cambie"
    }
    publicaciones {
        uuid id PK
        uuid gym_id FK
        uuid autor_id FK "coach o admin"
        text tipo "resultado | noticia | evento"
        text cuerpo
        date fecha_evento "solo en evento"
        uuid resultado_id FK "solo en resultado; uno por resultado"
        bool oculta
        uuid oculta_por FK
    }
    reacciones {
        uuid gym_id FK
        uuid publicacion_id PK
        uuid miembro_id PK
        text tipo "fuego | fuerza | aplauso"
    }
    notas_coach {
        uuid id PK
        uuid gym_id FK
        uuid miembro_id FK "el atleta"
        uuid autor_id FK
        text cuerpo
    }
```

- **Publicar un resultado en el muro (F7-06)** exige un consentimiento `publicar_resultados` vigente del atleta. Se valida en la base de datos al insertar la publicación.
- **Pesos:** el resultado guarda el peso en la unidad del WOD (`wods.unidad_peso`, kg o lb), la misma en que el coach escribió las cargas. Los récords (F7-04) convierten cuando haga falta.
- **Récords personales (F7-04):** cada fila es una marca; el récord no se guarda aparte, es la mejor marca (en tiempo, la menor; en lo demás, la mayor). La unidad sale de cómo se mide el movimiento; en peso, el atleta anota en kg o lb y la app convierte para comparar. Un movimiento con marcas no se borra: se desactiva.
- **Un resultado por atleta y WOD (F7-01):** guardarlo otra vez lo corrige. Lleva al menos un dato: tiempo, rondas y reps, peso o un marcador libre.
- **La racha de asistencia (F7-10)** no se guarda: `mi_constancia()` la calcula a partir de `reservas` con estado `asistio`. Cuenta semanas seguidas (de lunes a domingo) con al menos una clase; la semana en curso no la rompe mientras no termine. La meta es una sola por atleta (clases al mes) y vale hasta que la cambie.

## 7. Auditoría

```mermaid
erDiagram
    auditoria {
        bigint id PK
        uuid gym_id FK
        uuid actor_id FK "miembro que hizo la acción"
        text accion "aprobar_pago | levantar_penalizacion | leer_ficha_salud | ..."
        text tabla
        uuid registro_id
        jsonb antes
        jsonb despues
        timestamptz creado_en
    }
```

- **Solo se inserta, nunca se edita ni se borra.** Ningún rol tiene permiso de `update` o `delete` sobre esta tabla.
- **Los cambios** en pagos, planes, membresías, penalizaciones y fichas de salud se registran con triggers.
- **Las lecturas de fichas de salud** se registran haciendo que el coach y el admin las consulten por medio de una función, porque Postgres no tiene triggers de lectura.

## Decisiones tomadas

Las tomó el dueño del gym el 2026-12-28.

1. **Un coach también puede reservar como atleta,** y además puede reservar a nombre de un atleta que se lo pida. Por eso `miembros.roles` es una lista y `reservas` guarda `reservada_por`.
2. **El atleta ve el WOD de hoy y los de días anteriores,** nunca los futuros. Esto cambia la regla del plan, que decía "visible solo el día que le corresponde".
3. **Los datos del perfil van por gym** (en `miembros`), pensando en que la app se use en más gyms.
4. **No hay cupo por estación.** Solo existe el cupo general de cada sesión.

Las demás decisiones abiertas del plan (cancelación tardía, clases sin usar del paquete, hora de apertura del sábado) caben en este diseño con cualquier respuesta, y se decidirán en las fases 2, 3 y 5.
