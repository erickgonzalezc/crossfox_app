import { createBrowserRouter } from 'react-router'

import { Equipo } from '@/paginas/admin/equipo'
import { Clases } from '@/paginas/admin/clases'
import { EditorWod } from '@/paginas/admin/editor-wod'
import { Equipamiento } from '@/paginas/admin/equipamiento'
import { Movimientos } from '@/paginas/admin/movimientos'
import { Biblioteca } from '@/paginas/admin/biblioteca'
import { Ciclos, DetalleCiclo } from '@/paginas/admin/ciclos'
import { Planes } from '@/paginas/admin/planes'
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
import { InicioApp } from '@/paginas/inicio-app'
import { ErrorDeRuta, NoEncontrado } from '@/paginas/no-encontrado'
import { NuevaClave } from '@/paginas/nueva-clave'
import { Pagos } from '@/paginas/pagos'
import { Pendiente } from '@/paginas/pendiente'
import { Perfil } from '@/paginas/perfil'
import { Recuperar } from '@/paginas/recuperar'
import { Registro } from '@/paginas/registro'
import { WodDelDia } from '@/paginas/wod'
import { Reservas } from '@/paginas/reservas'
import { GymRaiz } from './gym'
import { LayoutAdmin, LayoutAtleta } from './layouts'
import { RequiereSesion, RequiereStaff } from './requiere-sesion'

// Mapa de URL (docs/rutas.md). Las pantallas pendientes indican el ticket que las construye.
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
          { path: 'entrar', Component: Entrar },
          { path: 'registro', Component: Registro },
          { path: 'recuperar', Component: Recuperar },
          { path: 'nueva-clave', Component: NuevaClave },
          { path: 'invitacion', Component: Invitacion },
          {
            // Con sesión: las secciones de atleta y admin.
            Component: RequiereSesion,
            children: [
              {
                Component: LayoutAtleta,
                children: [
                  { index: true, Component: Inicio },
                  { path: 'reservas', element: <Reservas /> },
                  { path: 'wod', Component: WodDelDia },
                  { path: 'muro', element: <Pendiente pantalla="muro" ticket="F7-07" /> },
                  { path: 'perfil', Component: Perfil },
                  { path: 'perfil/salud', Component: FichaSalud },
                  { path: 'perfil/contactos', Component: ContactosEmergencia },
                  { path: 'perfil/datos', Component: MisDatos },
                  { path: 'perfil/consentimientos', Component: Consentimientos },
                  { path: 'pagos', Component: Pagos },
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
                      { path: 'gestion', Component: Gestion },
                      { path: 'clases', Component: Clases },
                      { path: 'wod', Component: EditorWod },
                      { path: 'wod/movimientos', Component: Movimientos },
                      { path: 'wod/biblioteca', Component: Biblioteca },
                      { path: 'wod/ciclos', Component: Ciclos },
                      { path: 'wod/ciclos/:id', Component: DetalleCiclo },
                      { path: 'equipamiento', Component: Equipamiento },
                      { path: 'atletas', Component: Atletas },
                      { path: 'pagos', Component: PagosAdmin },
                      { path: 'planes', Component: Planes },
                      { path: 'muro', element: <Pendiente pantalla="muroAdmin" ticket="F7-07" /> },
                      { path: 'equipo', Component: Equipo },
                      // Mi perfil del staff: las mismas pantallas que el atleta.
                      { path: 'perfil', Component: Perfil },
                      { path: 'perfil/salud', Component: FichaSalud },
                      { path: 'perfil/contactos', Component: ContactosEmergencia },
                      { path: 'perfil/datos', Component: MisDatos },
                      { path: 'perfil/consentimientos', Component: Consentimientos },
                    ],
                  },
                ],
              },
            ],
          },
          { path: '*', Component: NoEncontrado },
        ],
      },
      { path: '*', Component: NoEncontrado },
    ],
  },
])
