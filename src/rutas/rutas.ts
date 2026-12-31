// Única fuente de las URL de la app. Las pantallas nunca escriben rutas a mano:
// usan estas funciones, para que cambiar una ruta sea cambiarla en un solo lugar.
//
// F0-15: las URL van en inglés, como es el estándar; los textos de la
// pantalla siguen en el idioma elegido. Las direcciones viejas en español
// redirigen a estas (redirecciones.tsx), para no romper enlaces ya compartidos.

export const rutasAtleta = {
  inicio: (gym: string) => `/${gym}`,
  reservas: (gym: string) => `/${gym}/bookings`,
  wod: (gym: string) => `/${gym}/wod`,
  /** F7-03: el historial de resultados del atleta. */
  resultados: (gym: string) => `/${gym}/wod/results`,
  /** F7-04: los récords personales; con un movimiento, su detalle (?movement=). */
  records: (gym: string, movimiento?: string) => `/${gym}/records${movimiento ? `?movement=${movimiento}` : ''}`,
  muro: (gym: string) => `/${gym}/feed`,
  perfil: (gym: string) => `/${gym}/profile`,
  salud: (gym: string) => `/${gym}/profile/health`,
  contactos: (gym: string) => `/${gym}/profile/emergency-contacts`,
  misDatos: (gym: string) => `/${gym}/profile/personal-info`,
  consentimientos: (gym: string) => `/${gym}/profile/consents`,
  pagos: (gym: string) => `/${gym}/payments`,
  entrar: (gym: string) => `/${gym}/login`,
  recuperar: (gym: string) => `/${gym}/forgot-password`,
  /** El enlace que el admin envía a un coach (F1-04). */
  invitacion: (gym: string, token: string) => `/${gym}/invite?token=${encodeURIComponent(token)}`,
  nuevaClave: (gym: string) => `/${gym}/new-password`,
  /** Con el código, el enlace que comparte el admin abre el formulario directo. */
  registro: (gym: string, codigo?: string) =>
    codigo ? `/${gym}/signup?code=${encodeURIComponent(codigo)}` : `/${gym}/signup`,
}

/** F6-02/F6-03: el filtro de Atletas en la URL (?filter=), en inglés. */
export const filtrosAtletas = {
  todos: 'all',
  por_vencer: 'expiring',
  vencida: 'expired',
  sin_venir: 'not-coming',
  sin_plan: 'no-plan',
  activa: 'active',
  congelada: 'frozen',
} as const
export type FiltroAtletas = keyof typeof filtrosAtletas

export const rutasAdmin = {
  panel: (gym: string) => `/${gym}/admin`,
  gestion: (gym: string) => `/${gym}/admin/management`,
  /** F2-16: con 'ajustes' abre la pestaña de ajustes (?tab=settings), donde están los tipos de clase. */
  clases: (gym: string, pestana?: 'ajustes') => `/${gym}/admin/classes${pestana ? '?tab=settings' : ''}`,
  /** F7-12: los resultados de un día, por WOD (?date=; sin fecha, hoy). */
  resultados: (gym: string, fecha?: string) => `/${gym}/admin/classes/results${fecha ? `?date=${fecha}` : ''}`,
  wod: (gym: string) => `/${gym}/admin/wod`,
  equipamiento: (gym: string) => `/${gym}/admin/equipment`,
  movimientos: (gym: string) => `/${gym}/admin/wod/movements`,
  biblioteca: (gym: string) => `/${gym}/admin/wod/library`,
  ciclos: (gym: string) => `/${gym}/admin/wod/cycles`,
  ciclo: (gym: string, id: string) => `/${gym}/admin/wod/cycles/${id}`,
  /**
   * El formulario del WOD en su propia página: nuevo (date, athlete para un
   * programa personal), editar (id) o duplicar (copy). cycle: programando un
   * ciclo; library: un WOD nuevo de la biblioteca (F4-07).
   */
  escribirWod: (
    gym: string,
    p: { date?: string; id?: string; copy?: string; athlete?: string; cycle?: string; library?: '1' },
  ) => {
    const q = new URLSearchParams(Object.entries(p).filter((e): e is [string, string] => !!e[1]))
    return `/${gym}/admin/wod/edit?${q.toString()}`
  },
  /** El editor en un día, programando un ciclo (F4-07). */
  wodEnFecha: (gym: string, fecha: string, ciclo?: string) =>
    `/${gym}/admin/wod?date=${fecha}${ciclo ? `&cycle=${ciclo}` : ''}`,
  /** Con un filtro (F6-03), abre la lista ya filtrada: ?filter=not-coming. */
  atletas: (gym: string, filtro?: FiltroAtletas) =>
    `/${gym}/admin/athletes${filtro ? `?filter=${filtrosAtletas[filtro]}` : ''}`,
  pagos: (gym: string) => `/${gym}/admin/payments`,
  planes: (gym: string) => `/${gym}/admin/plans`,
  muro: (gym: string) => `/${gym}/admin/feed`,
  equipo: (gym: string) => `/${gym}/admin/team`,
  /** Mi perfil, para el staff: las mismas pantallas que el atleta (useRutasPerfil). */
  perfil: (gym: string) => `/${gym}/admin/profile`,
  salud: (gym: string) => `/${gym}/admin/profile/health`,
  contactos: (gym: string) => `/${gym}/admin/profile/emergency-contacts`,
  misDatos: (gym: string) => `/${gym}/admin/profile/personal-info`,
  consentimientos: (gym: string) => `/${gym}/admin/profile/consents`,
}

/**
 * F0-15: las URL pasaron del español al inglés. Estas son las direcciones
 * viejas, relativas a /{gym}, con su equivalente nuevo. Así no se rompen los
 * enlaces ya compartidos (el de registro por WhatsApp, las invitaciones) ni
 * los marcadores. Las usa el router con Redirigir (redirecciones.tsx).
 */
export const RUTAS_VIEJAS: Record<string, string> = {
  entrar: 'login',
  registro: 'signup',
  recuperar: 'forgot-password',
  'nueva-clave': 'new-password',
  invitacion: 'invite',
  reservas: 'bookings',
  muro: 'feed',
  pagos: 'payments',
  perfil: 'profile',
  'perfil/salud': 'profile/health',
  'perfil/contactos': 'profile/emergency-contacts',
  'perfil/datos': 'profile/personal-info',
  'perfil/consentimientos': 'profile/consents',
  'admin/gestion': 'admin/management',
  'admin/clases': 'admin/classes',
  'admin/equipamiento': 'admin/equipment',
  'admin/wod/movimientos': 'admin/wod/movements',
  'admin/wod/biblioteca': 'admin/wod/library',
  'admin/wod/ciclos': 'admin/wod/cycles',
  'admin/wod/ciclos/:id': 'admin/wod/cycles/:id',
  'admin/atletas': 'admin/athletes',
  'admin/pagos': 'admin/payments',
  'admin/planes': 'admin/plans',
  'admin/muro': 'admin/feed',
  'admin/equipo': 'admin/team',
  'admin/perfil': 'admin/profile',
  'admin/perfil/salud': 'admin/profile/health',
  'admin/perfil/contactos': 'admin/profile/emergency-contacts',
  'admin/perfil/datos': 'admin/profile/personal-info',
  'admin/perfil/consentimientos': 'admin/profile/consents',
}
