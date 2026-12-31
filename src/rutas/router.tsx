import { createBrowserRouter } from 'react-router'

import { Equipo } from '@/paginas/admin/equipo'
import { Clases } from '@/paginas/admin/clases'
import { EditorWod } from '@/paginas/admin/editor-wod'
import { EscribirWod } from '@/paginas/admin/escribir-wod'
import { Equipamiento } from '@/paginas/admin/equipamiento'
import { Movimientos } from '@/paginas/admin/movimientos'
import { Biblioteca } from '@/paginas/admin/biblioteca'
import { Ciclos, DetalleCiclo } from '@/paginas/admin/ciclos'
import { Planes } from '@/paginas/admin/planes'
import { ResultadosDelDia } from '@/paginas/admin/resultados-dia'
import { PagosAdmin } from '@/paginas/admin/pagos'
import { Atletas } from '@/paginas/admin/atletas'
import { Gestion } from '@/paginas/admin/gestion'
import { PanelAdmin } from '@/paginas/admin/panel'
import { Consentimientos } from '@/paginas/consentimientos'
import { ContactosEmergencia } from '@/paginas/contactos-emergencia'
import { Entrar } from '@/paginas/entrar'
import { FichaSalud } from '@/paginas/ficha-salud'
import { Inicio } from '@/paginas/inicio'
import { Invitacion } from '@/paginas/invitacion'
import { MisDatos } from '@/paginas/mis-datos'
import { Muro } from '@/paginas/muro'
import { InicioApp } from '@/paginas/inicio-app'
import { ErrorDeRuta, NoEncontrado } from '@/paginas/no-encontrado'
import { NuevaClave } from '@/paginas/nueva-clave'
import { Pagos } from '@/paginas/pagos'
import { Perfil } from '@/paginas/perfil'
import { Recuperar } from '@/paginas/recuperar'
import { Registro } from '@/paginas/registro'
import { WodDelDia } from '@/paginas/wod'
import { Reservas } from '@/paginas/reservas'
import { MisRecords } from '@/paginas/records'
import { MisResultados } from '@/paginas/resultados'
import { GymRaiz } from './gym'
import { LayoutAdmin, LayoutAtleta } from './layouts'
import { Redirigir } from './redirecciones'
import { RequiereSesion, RequiereStaff } from './requiere-sesion'
import { RUTAS_VIEJAS } from './rutas'

// Mapa de URL (docs/rutas.md), en inglés desde F0-15. Las pantallas pendientes indican el ticket que las construye.
export const router = createBrowserRouter([
  {
    ErrorBoundary: ErrorDeRuta,
    children: [
      { path: '/', Component: InicioApp },
      {
        path: '/:gym',
        Component: GymRaiz,
        children: [
          // Sin sesión: entrar, crear cuenta, recuperar la contraseña y abrir una invitación.
          { path: 'login', Component: Entrar },
          { path: 'signup', Component: Registro },
          { path: 'forgot-password', Component: Recuperar },
          { path: 'new-password', Component: NuevaClave },
          { path: 'invite', Component: Invitacion },
          {
            // Con sesión: las secciones de atleta y admin.
            Component: RequiereSesion,
            children: [
              {
                Component: LayoutAtleta,
                children: [
                  { index: true, Component: Inicio },
                  { path: 'bookings', element: <Reservas /> },
                  { path: 'wod', Component: WodDelDia },
                  { path: 'wod/results', Component: MisResultados },
                  { path: 'records', Component: MisRecords },
                  { path: 'feed', Component: Muro },
                  { path: 'profile', Component: Perfil },
                  { path: 'profile/health', Component: FichaSalud },
                  { path: 'profile/emergency-contacts', Component: ContactosEmergencia },
                  { path: 'profile/personal-info', Component: MisDatos },
                  { path: 'profile/consents', Component: Consentimientos },
                  { path: 'payments', Component: Pagos },
                ],
              },
              {
                // Solo coach y admin; el atleta ve acceso denegado.
                path: 'admin',
                Component: RequiereStaff,
                children: [
                  {
                    Component: LayoutAdmin,
                    children: [
                      { index: true, Component: PanelAdmin },
                      { path: 'management', Component: Gestion },
                      { path: 'classes', Component: Clases },
                      { path: 'classes/results', Component: ResultadosDelDia },
                      { path: 'wod', Component: EditorWod },
                      { path: 'wod/edit', Component: EscribirWod },
                      { path: 'wod/movements', Component: Movimientos },
                      { path: 'wod/library', Component: Biblioteca },
                      { path: 'wod/cycles', Component: Ciclos },
                      { path: 'wod/cycles/:id', Component: DetalleCiclo },
                      { path: 'equipment', Component: Equipamiento },
                      { path: 'athletes', Component: Atletas },
                      { path: 'payments', Component: PagosAdmin },
                      { path: 'plans', Component: Planes },
                      { path: 'feed', Component: Muro },
                      { path: 'team', Component: Equipo },
                      // Mi perfil del staff: las mismas pantallas que el atleta.
                      { path: 'profile', Component: Perfil },
                      { path: 'profile/health', Component: FichaSalud },
                      { path: 'profile/emergency-contacts', Component: ContactosEmergencia },
                      { path: 'profile/personal-info', Component: MisDatos },
                      { path: 'profile/consents', Component: Consentimientos },
                    ],
                  },
                ],
              },
            ],
          },
          // F0-15: las direcciones viejas en español llevan a las nuevas.
          ...Object.entries(RUTAS_VIEJAS).map(([vieja, nueva]) => ({ path: vieja, element: <Redirigir a={nueva} /> })),
          { path: '*', Component: NoEncontrado },
        ],
      },
      { path: '*', Component: NoEncontrado },
    ],
  },
])
