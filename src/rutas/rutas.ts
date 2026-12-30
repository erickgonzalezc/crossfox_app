// Única fuente de las URL de la app. Las pantallas nunca escriben rutas a mano:
// usan estas funciones, para que cambiar una ruta sea cambiarla en un solo lugar.

export const rutasAtleta = {
  inicio: (gym: string) => `/${gym}`,
  reservas: (gym: string) => `/${gym}/reservas`,
  wod: (gym: string) => `/${gym}/wod`,
  muro: (gym: string) => `/${gym}/muro`,
  perfil: (gym: string) => `/${gym}/perfil`,
  salud: (gym: string) => `/${gym}/perfil/salud`,
  contactos: (gym: string) => `/${gym}/perfil/contactos`,
  misDatos: (gym: string) => `/${gym}/perfil/datos`,
  consentimientos: (gym: string) => `/${gym}/perfil/consentimientos`,
  pagos: (gym: string) => `/${gym}/pagos`,
  entrar: (gym: string) => `/${gym}/entrar`,
  recuperar: (gym: string) => `/${gym}/recuperar`,
  /** El enlace que el admin envía a un coach (F1-04). */
  invitacion: (gym: string, token: string) => `/${gym}/invitacion?token=${encodeURIComponent(token)}`,
  nuevaClave: (gym: string) => `/${gym}/nueva-clave`,
  /** Con el código, el enlace que comparte el admin abre el formulario directo. */
  registro: (gym: string, codigo?: string) =>
    codigo ? `/${gym}/registro?codigo=${encodeURIComponent(codigo)}` : `/${gym}/registro`,
}

export const rutasAdmin = {
  panel: (gym: string) => `/${gym}/admin`,
  gestion: (gym: string) => `/${gym}/admin/gestion`,
  clases: (gym: string) => `/${gym}/admin/clases`,
  wod: (gym: string) => `/${gym}/admin/wod`,
  equipamiento: (gym: string) => `/${gym}/admin/equipamiento`,
  movimientos: (gym: string) => `/${gym}/admin/wod/movimientos`,
  biblioteca: (gym: string) => `/${gym}/admin/wod/biblioteca`,
  ciclos: (gym: string) => `/${gym}/admin/wod/ciclos`,
  ciclo: (gym: string, id: string) => `/${gym}/admin/wod/ciclos/${id}`,
  /** El editor en un día, programando un ciclo (F4-07). */
  wodEnFecha: (gym: string, fecha: string, ciclo?: string) =>
    `/${gym}/admin/wod?fecha=${fecha}${ciclo ? `&ciclo=${ciclo}` : ''}`,
  atletas: (gym: string) => `/${gym}/admin/atletas`,
  pagos: (gym: string) => `/${gym}/admin/pagos`,
  planes: (gym: string) => `/${gym}/admin/planes`,
  muro: (gym: string) => `/${gym}/admin/muro`,
  equipo: (gym: string) => `/${gym}/admin/equipo`,
  /** Mi perfil, para el staff: las mismas pantallas que el atleta (useRutasPerfil). */
  perfil: (gym: string) => `/${gym}/admin/perfil`,
  salud: (gym: string) => `/${gym}/admin/perfil/salud`,
  contactos: (gym: string) => `/${gym}/admin/perfil/contactos`,
  misDatos: (gym: string) => `/${gym}/admin/perfil/datos`,
  consentimientos: (gym: string) => `/${gym}/admin/perfil/consentimientos`,
}
