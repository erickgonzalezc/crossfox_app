import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'

import { PantallaAcceso } from '@/components/formulario'
import { useGym } from '@/rutas/contexto-gym'
import { rutasAtleta } from '@/rutas/rutas'

/**
 * /{gym}/forgot-password (F1-18): la versión de prueba no envía correos. Quien
 * olvidó su contraseña le pide al admin del gym una temporal, y al entrar
 * con ella la app le pide poner la suya.
 */
export function Recuperar() {
  const { t } = useTranslation()
  const gym = useGym()

  return (
    <PantallaAcceso gym={gym.nombre} titulo={t('auth.recuperarTitulo')}>
      <p className="text-muted-foreground">{t('auth.recuperarDetalle', { gym: gym.nombre })}</p>
      <ol className="flex list-decimal flex-col gap-2 pl-5 text-sm">
        <li>{t('auth.recuperarPaso1')}</li>
        <li>{t('auth.recuperarPaso2')}</li>
        <li>{t('auth.recuperarPaso3')}</li>
      </ol>
      <p className="text-center text-sm">
        <Link to={rutasAtleta.entrar(gym.slug)} className="font-semibold text-primary">
          {t('auth.volverEntrar')}
        </Link>
      </p>
    </PantallaAcceso>
  )
}
