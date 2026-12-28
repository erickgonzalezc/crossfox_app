import { createBrowserRouter } from 'react-router'

import { InicioApp } from '@/paginas/inicio-app'
import { ErrorDeRuta, NoEncontrado } from '@/paginas/no-encontrado'
import { Pendiente } from '@/paginas/pendiente'
import { GymRaiz } from './gym'
import { LayoutAdmin, LayoutAtleta } from './layouts'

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
          // Sin la navegación del atleta: todavía no hay sesión.
          { path: 'entrar', element: <Pendiente titulo="Entrar" ticket="F1-01" /> },
          { path: 'registro', element: <Pendiente titulo="Crear cuenta" ticket="F1-11" /> },
          {
            Component: LayoutAtleta,
            children: [
              { index: true, element: <Pendiente titulo="Inicio" ticket="F1-14" /> },
              { path: 'reservas', element: <Pendiente titulo="Reservas" ticket="F3-07" /> },
              { path: 'wod', element: <Pendiente titulo="WOD del día" ticket="F4-04" /> },
              { path: 'muro', element: <Pendiente titulo="Muro" ticket="F7-07" /> },
              { path: 'perfil', element: <Pendiente titulo="Perfil" ticket="F1-05" /> },
              { path: 'pagos', element: <Pendiente titulo="Pagos" ticket="F2-09" /> },
            ],
          },
          {
            path: 'admin',
            Component: LayoutAdmin,
            children: [
              { index: true, element: <Pendiente titulo="Panel" ticket="F6-01" /> },
              { path: 'clases', element: <Pendiente titulo="Clases" ticket="F3-01" /> },
              { path: 'wod', element: <Pendiente titulo="WOD" ticket="F4-02" /> },
              { path: 'atletas', element: <Pendiente titulo="Atletas" ticket="F6-02" /> },
              { path: 'pagos', element: <Pendiente titulo="Pagos" ticket="F2-07" /> },
              { path: 'planes', element: <Pendiente titulo="Planes" ticket="F2-02" /> },
              { path: 'muro', element: <Pendiente titulo="Muro" ticket="F7-07" /> },
            ],
          },
          { path: '*', Component: NoEncontrado },
        ],
      },
      { path: '*', Component: NoEncontrado },
    ],
  },
])
