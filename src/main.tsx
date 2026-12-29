import { StrictMode } from 'react'
import { createRoot } from 'react-dom/client'
import { RouterProvider } from 'react-router'

import './i18n'
import './index.css'
import { escucharInstalacion } from './lib/instalar'
import { registrarServiceWorker } from './lib/registrar-sw'
import { router } from './rutas/router'
import { ProveedorSesion } from './sesion/proveedor-sesion'

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    <ProveedorSesion>
      <RouterProvider router={router} />
    </ProveedorSesion>
  </StrictMode>,
)

registrarServiceWorker()
escucharInstalacion()
