# Diseño (F0-08)

El diseño aprobado del MVP está en el canvas [Diseño de pantallas del MVP](https://claude.ai/artifact/45KK17v6i4VgfR1tMZGS1o), aprobado el 2026-12-28. Tiene cinco pantallas de celular (reservas, WOD del día, perfil, pase de lista del coach y pagos pendientes del admin) y el tablero del sistema visual. Este documento resume las reglas que el código debe seguir.

## Estilo

Un solo tema **oscuro**, igual para todos los gyms, pensado primero para el celular.

| Uso | Token CSS | Clase de Tailwind | Valor |
|---|---|---|---|
| Fondo | `--background` | `bg-background` | `#0B0D10` |
| Superficie (tarjetas, barras) | `--card` | `bg-card` | `#15181D` |
| Superficie elevada (avatares, fotos) | `--elevada` | `bg-elevada` | `#1E232A` |
| Bordes | `--border` | `border` | `#2A3038` |
| Texto | `--foreground` | `text-foreground` | `#F2F4F7` |
| Texto secundario | `--muted-foreground` | `text-muted-foreground` | `#A3ACB9` |
| Éxito (asistió) | `--exito` | `text-exito`, `bg-exito` | `#3DD68C` |
| Alerta (lesión, lista de espera) | `--alerta` | `text-alerta` | `#FFB547` |
| Peligro (vencida, no-show) | `--destructive` | `text-destructive` | `#FF6B6B` |
| Info (avisos) | `--info` | `text-info` | `#5AB0FF` |
| **Acento del gym** | `--acento` = `--primary` | `bg-primary`, `text-primary` | Lima `#C6F432` por defecto |

Los tokens están en [src/index.css](../src/index.css). Los componentes de shadcn/ui ya los usan: un `<Button>` normal sale con el acento del gym.

**Tipografía:**
- **Barlow Condensed 700 en mayúsculas** para títulos, horas y números del WOD. Se usa con la clase `titulo`, por ejemplo `<h1 className="titulo text-[34px]">`.
- **Inter** para todo lo demás. Tamaños: 15 px el texto, 13 px el detalle y 11 px como mínimo.

Las fuentes vienen en paquetes npm y la app las sirve ella misma, sin Google Fonts. Así no se comparte la visita del atleta con terceros y las fuentes quedan disponibles sin conexión en la PWA.

**Reglas:**
- Botones y zonas táctiles de 44 px o más.
- Los estados siempre llevan texto o icono, nunca solo color.
- Esquinas de 12 px en botones y campos, y de 16 px (`rounded-2xl`) en tarjetas.

## Personalización por gym

| Cada gym cambia | No cambia |
|---|---|
| Logo, nombre y **color de acento**. El acento se usa en botones, selección, pestaña activa y barras de cupo. | Fondos, textos y colores de estado. Así la app siempre se lee bien y una alerta de lesión se ve igual en todos los gyms. |

El admin lo configura en Admin › Configuración › Identidad del gym (pantalla del canvas, por construir). Puede elegir uno de los cuatro acentos propuestos o el color de su marca:

| Acento | Valor | Contraste sobre tarjeta |
|---|---|---|
| Lima (por defecto) | `#C6F432` | 13,9 : 1 |
| Naranja | `#FF7A45` | 6,9 : 1 |
| Azul | `#5AB0FF` | 7,7 : 1 |
| Rosa | `#FF5C93` | 6,1 : 1 |

**Control de contraste** ([src/tema/acento.ts](../src/tema/acento.ts)): el acento debe tener al menos 4,5 : 1 de contraste sobre las tarjetas (WCAG AA). Si un gym elige un color que no lo cumple, `acentoLegible()` lo aclara hasta el tono más cercano que sí se lee. Por ejemplo, un azul marino `#1A3A8F` pasa a `#6A7FB6`. La pantalla de configuración debe mostrar esa sugerencia antes de guardar.

**Cómo se aplica:** al entrar a `/{gym}/...`, la app pone el acento del gym en la variable `--acento` con `aplicarAcento()`. Por ahora usa el acento por defecto. En F1-02, el acento, el nombre y el logo se leerán de la configuración del gym en la base.
