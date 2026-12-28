import { useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'

import { Aviso, BotonPrincipal, Campo, PantallaAcceso } from '@/components/formulario'
import { buttonVariants } from '@/components/ui/button'
import { supabase } from '@/lib/supabase'
import { useGym } from '@/rutas/contexto-gym'
import { rutasAtleta } from '@/rutas/rutas'
import { useSesion } from '@/sesion/contexto-sesion'
import { CLAVE_MINIMA, errorAuth, type ErrorAuth } from '@/sesion/errores-auth'

/**
 * /{gym}/nueva-clave: pone una contraseña nueva. Llega aquí el enlace de
 * /recuperar (Supabase abre una sesión de recuperación) y también quien ya
 * tiene sesión y la quiere cambiar desde su perfil.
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
    // El enlace venció, ya se usó o se abrió en otro navegador.
    return (
      <PantallaAcceso gym={gym.nombre} titulo={t('auth.nuevaClaveTitulo')}>
        <Aviso tipo="error">{t('auth.enlaceVencido')}</Aviso>
        <Link
          to={rutasAtleta.recuperar(gym.slug)}
          className={buttonVariants({ className: 'h-13 w-full rounded-[14px] text-[15px] font-bold' })}
        >
          {t('auth.pedirOtroEnlace')}
        </Link>
      </PantallaAcceso>
    )
  }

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
    if (error) setError(errorAuth(error))
    else setLista(true)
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
            {t('auth.nuevaClaveDetalle', { correo: sesion.sesion.user.email ?? '' })}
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
        </form>
      )}
    </PantallaAcceso>
  )
}
