import { useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'

import { Aviso, BotonPrincipal, Campo, PantallaAcceso } from '@/components/formulario'
import { Button, buttonVariants } from '@/components/ui/button'
import { supabase } from '@/lib/supabase'
import { useGym } from '@/rutas/contexto-gym'
import { rutasAtleta } from '@/rutas/rutas'
import { tieneClaveTemporal } from '@/sesion/clave-temporal'
import { useSesion } from '@/sesion/contexto-sesion'
import { CLAVE_MINIMA, errorAuth, type ErrorAuth } from '@/sesion/errores-auth'

/**
 * /{gym}/new-password: pone una contraseña nueva. Llega aquí quien ya tiene
 * sesión y la quiere cambiar desde su perfil, y quien entró con una
 * contraseña temporal del admin (F1-18): a esa persona la app no la deja
 * usar nada más hasta que ponga la suya.
 */
export function NuevaClave() {
  const { t } = useTranslation()
  const gym = useGym()
  const sesion = useSesion()
  const [clave, setClave] = useState('')
  const [repetir, setRepetir] = useState('')
  const [ocupado, setOcupado] = useState(false)
  const [error, setError] = useState<ErrorAuth | 'noCoinciden' | null>(null)
  const [lista, setLista] = useState(false)

  if (sesion.estado === 'cargando') {
    return <div className="min-h-svh" aria-busy="true" />
  }

  if (sesion.estado === 'sin-sesion') {
    // Para cambiar la contraseña hay que entrar primero (con la temporal, si
    // se la dio el admin).
    return (
      <PantallaAcceso gym={gym.nombre} titulo={t('auth.nuevaClaveTitulo')}>
        <p className="text-muted-foreground">{t('auth.nuevaClaveSinSesion')}</p>
        <Link
          to={rutasAtleta.entrar(gym.slug)}
          className={buttonVariants({ className: 'h-13 w-full rounded-[14px] text-[15px] font-bold' })}
        >
          {t('auth.irEntrar')}
        </Link>
      </PantallaAcceso>
    )
  }

  const temporal = tieneClaveTemporal(sesion.sesion)

  async function guardar(evento: FormEvent) {
    evento.preventDefault()
    if (clave.length < CLAVE_MINIMA) {
      setError('claveDebil')
      return
    }
    if (clave !== repetir) {
      setError('noCoinciden')
      return
    }
    setOcupado(true)
    setError(null)
    const { error } = await supabase.auth.updateUser({ password: clave })
    if (error) {
      setError(errorAuth(error))
      setOcupado(false)
      return
    }
    // La base quitó la marca de contraseña temporal; la sesión se renueva
    // para que el token nuevo ya no la traiga.
    if (temporal) await supabase.auth.refreshSession()
    setLista(true)
    setOcupado(false)
  }

  return (
    <PantallaAcceso gym={gym.nombre} titulo={t('auth.nuevaClaveTitulo')}>
      {lista ? (
        <>
          <Aviso tipo="ok">{t('auth.claveCambiada')}</Aviso>
          <Link
            to={rutasAtleta.entrar(gym.slug)}
            className={buttonVariants({ className: 'h-13 w-full rounded-[14px] text-[15px] font-bold' })}
          >
            {t('auth.continuar')}
          </Link>
        </>
      ) : (
        <form onSubmit={guardar} className="flex flex-col gap-4">
          <p className="text-muted-foreground">
            {t(temporal ? 'auth.nuevaClaveTemporal' : 'auth.nuevaClaveDetalle', {
              correo: sesion.sesion.user.email ?? '',
            })}
          </p>
          <Campo
            etiqueta={t('auth.claveNueva')}
            ayuda={t('auth.claveAyuda')}
            type="password"
            autoComplete="new-password"
            required
            minLength={CLAVE_MINIMA}
            value={clave}
            onChange={(e) => setClave(e.target.value)}
          />
          <Campo
            etiqueta={t('auth.claveRepetir')}
            type="password"
            autoComplete="new-password"
            required
            value={repetir}
            onChange={(e) => setRepetir(e.target.value)}
          />
          {error === 'noCoinciden' && <Aviso tipo="error">{t('auth.clavesNoCoinciden')}</Aviso>}
          {error && error !== 'noCoinciden' && <Aviso tipo="error">{t(`auth.errores.${error}`)}</Aviso>}
          <BotonPrincipal type="submit" ocupado={ocupado} textoOcupado={t('auth.enviando')}>
            {t('auth.guardarClave')}
          </BotonPrincipal>
          {temporal && (
            <Button type="button" variant="ghost" className="h-11 rounded-xl" onClick={() => void supabase.auth.signOut()}>
              {t('auth.otraCuenta')}
            </Button>
          )}
        </form>
      )}
    </PantallaAcceso>
  )
}
