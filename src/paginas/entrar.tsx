import { useEffect, useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'
import { Link, Navigate } from 'react-router'

import { Aviso, BotonPrincipal, Campo, PantallaAcceso } from '@/components/formulario'
import { Button } from '@/components/ui/button'
import { supabase } from '@/lib/supabase'
import { useGym } from '@/rutas/contexto-gym'
import { rutasAdmin, rutasAtleta } from '@/rutas/rutas'
import { useSesion } from '@/sesion/contexto-sesion'
import { errorAuth, type ErrorAuth } from '@/sesion/errores-auth'
import { aceptarInvitacionGuardada, leerInvitacion } from '@/sesion/invitacion'
import { cargarMiMembresia, esStaff, type MiMembresia } from '@/sesion/membresia'

/** /{gym}/entrar: correo y contraseña, o enlace mágico por correo. */
export function Entrar() {
  const sesion = useSesion()

  if (sesion.estado === 'cargando') {
    return <div className="min-h-svh" aria-busy="true" />
  }
  if (sesion.estado === 'con-sesion') {
    return <DespuesDeEntrar />
  }
  return <FormularioEntrar />
}

function FormularioEntrar() {
  const { t } = useTranslation()
  const gym = useGym()
  const [modo, setModo] = useState<'clave' | 'enlace'>('clave')
  const [correo, setCorreo] = useState('')
  const [clave, setClave] = useState('')
  const [ocupado, setOcupado] = useState(false)
  const [error, setError] = useState<ErrorAuth | null>(null)
  const [enlaceEnviado, setEnlaceEnviado] = useState(false)

  async function enviar(evento: FormEvent) {
    evento.preventDefault()
    setOcupado(true)
    setError(null)

    if (modo === 'clave') {
      const { error } = await supabase.auth.signInWithPassword({ email: correo.trim(), password: clave })
      // Si entra, ProveedorSesion recibe la sesión y esta pantalla pasa a DespuesDeEntrar.
      if (error) setError(errorAuth(error))
    } else {
      const { error } = await supabase.auth.signInWithOtp({
        email: correo.trim(),
        options: {
          emailRedirectTo: `${window.location.origin}${rutasAtleta.entrar(gym.slug)}`,
          shouldCreateUser: false, // las cuentas nuevas se crean en /registro
        },
      })
      if (error) setError(errorAuth(error))
      else setEnlaceEnviado(true)
    }
    setOcupado(false)
  }

  return (
    <PantallaAcceso gym={gym.nombre} titulo={t('auth.entrarTitulo')}>
      <div role="group" aria-label={t('auth.entrarTitulo')} className="flex rounded-xl border bg-background p-1">
        {(['clave', 'enlace'] as const).map((m) => (
          <button
            key={m}
            type="button"
            aria-pressed={modo === m}
            onClick={() => {
              setModo(m)
              setError(null)
              setEnlaceEnviado(false)
            }}
            className={
              modo === m
                ? 'h-10 flex-1 rounded-[9px] bg-primary text-sm font-bold text-primary-foreground'
                : 'h-10 flex-1 rounded-[9px] text-sm font-semibold text-muted-foreground'
            }
          >
            {t(m === 'clave' ? 'auth.conClave' : 'auth.conEnlace')}
          </button>
        ))}
      </div>

      <form onSubmit={enviar} className="flex flex-col gap-4">
        <Campo
          etiqueta={t('auth.correo')}
          type="email"
          autoComplete="email"
          inputMode="email"
          required
          value={correo}
          onChange={(e) => setCorreo(e.target.value)}
        />
        {modo === 'clave' && (
          <Campo
            etiqueta={t('auth.clave')}
            type="password"
            autoComplete="current-password"
            required
            value={clave}
            onChange={(e) => setClave(e.target.value)}
          />
        )}
        {modo === 'clave' && (
          <Link to={rutasAtleta.recuperar(gym.slug)} className="-mt-1 self-end text-sm font-semibold text-primary">
            {t('auth.olvideClave')}
          </Link>
        )}
        {error && <Aviso tipo="error">{t(`auth.errores.${error}`)}</Aviso>}
        {enlaceEnviado && <Aviso tipo="ok">{t('auth.enlaceEnviado', { correo: correo.trim() })}</Aviso>}
        <BotonPrincipal type="submit" ocupado={ocupado} textoOcupado={t('auth.enviando')}>
          {t(modo === 'clave' ? 'auth.entrarBoton' : 'auth.enviarEnlace')}
        </BotonPrincipal>
      </form>

      <p className="text-center text-sm text-muted-foreground">
        {t('auth.sinCuenta')}{' '}
        <Link to={rutasAtleta.registro(gym.slug)} className="font-semibold text-primary">
          {t('auth.crearCuenta')}
        </Link>
      </p>
    </PantallaAcceso>
  )
}

type Paso =
  | { paso: 'buscando' }
  | { paso: 'listo'; membresia: MiMembresia }
  | { paso: 'no-miembro'; codigoInvalido: boolean }
  | { paso: 'error' }

/**
 * Con la sesión iniciada: busca mi membresía en este gym y me lleva a mi
 * sección. Si me registré en este gym y aún no soy miembro, me une solo.
 */
function DespuesDeEntrar() {
  const { t } = useTranslation()
  const gym = useGym()
  const sesion = useSesion()
  const usuario = sesion.estado === 'con-sesion' ? sesion.sesion.user : null
  const [paso, setPaso] = useState<Paso>({ paso: 'buscando' })
  const [uniendo, setUniendo] = useState(false)
  const [codigo, setCodigo] = useState('')

  /** Une la cuenta al gym; necesita el código vigente (F1-11). */
  async function unirme(codigo: string) {
    if (!usuario) return
    setUniendo(true)
    const datos = usuario.user_metadata as { nombre?: string; apellidos?: string }
    const { error } = await supabase.rpc('unirme_al_gym', {
      p_slug: gym.slug,
      p_codigo: codigo,
      p_nombre: datos.nombre ?? '',
      p_apellidos: datos.apellidos ?? '',
    })
    if (error?.code === '22023') {
      // El código cambió desde que se registró, o lo escribió mal.
      setPaso({ paso: 'no-miembro', codigoInvalido: true })
    } else if (error) {
      setPaso({ paso: 'error' })
    } else {
      const membresia = await cargarMiMembresia(gym.slug, usuario.id).catch(() => null)
      setPaso(membresia ? { paso: 'listo', membresia } : { paso: 'error' })
    }
    setUniendo(false)
  }

  useEffect(() => {
    if (!usuario) return
    let vigente = true
    const metadatos = usuario.user_metadata ?? {}
    const registradoAqui = metadatos.registro_gym === gym.slug

    async function buscar() {
      // Una invitación abierta en este navegador (F1-04) se acepta primero:
      // suma roles aunque la persona ya sea miembro.
      await aceptarInvitacionGuardada(gym.slug, leerInvitacion(gym.slug))
      let membresia = await cargarMiMembresia(gym.slug, usuario!.id)
      if (!membresia && registradoAqui && metadatos.registro_invitacion) {
        // Confirmó el correo en otro navegador: la invitación viene en su cuenta.
        if ((await aceptarInvitacionGuardada(gym.slug, String(metadatos.registro_invitacion))) === 'aceptada') {
          membresia = await cargarMiMembresia(gym.slug, usuario!.id)
        }
      }
      return membresia
    }

    buscar()
      .then((membresia) => {
        if (!vigente) return
        if (membresia) {
          setPaso({ paso: 'listo', membresia })
        } else if (registradoAqui && metadatos.registro_codigo) {
          // Se registró en este gym: se une con el código que usó, sin preguntar.
          void unirme(String(metadatos.registro_codigo))
        } else {
          setPaso({ paso: 'no-miembro', codigoInvalido: false })
        }
      })
      .catch(() => vigente && setPaso({ paso: 'error' }))
    return () => {
      vigente = false
    }
    // unirme solo se llama una vez, al no encontrar la membresía.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [gym.slug, usuario?.id])

  const salir = () => void supabase.auth.signOut()

  if (paso.paso === 'buscando') {
    return <div className="min-h-svh" aria-busy="true" />
  }

  if (paso.paso === 'listo') {
    if (paso.membresia.estado === 'inactivo') {
      return (
        <PantallaAcceso gym={gym.nombre} titulo={t('auth.inactivoTitulo')}>
          <p className="text-muted-foreground">{t('auth.inactivoDetalle')}</p>
          <Button variant="outline" className="h-11 rounded-xl" onClick={salir}>
            {t('auth.otraCuenta')}
          </Button>
        </PantallaAcceso>
      )
    }
    const destino = esStaff(paso.membresia) ? rutasAdmin.panel(gym.slug) : rutasAtleta.inicio(gym.slug)
    return <Navigate to={destino} replace />
  }

  if (paso.paso === 'no-miembro') {
    return (
      <PantallaAcceso gym={gym.nombre} titulo={t('auth.noMiembroTitulo')}>
        <p className="text-muted-foreground">{t('auth.noMiembroDetalle', { gym: gym.nombre })}</p>
        <form
          onSubmit={(e) => {
            e.preventDefault()
            void unirme(codigo)
          }}
          className="flex flex-col gap-4"
        >
          <Campo
            etiqueta={t('auth.codigo')}
            autoComplete="off"
            autoCapitalize="characters"
            spellCheck={false}
            required
            maxLength={40}
            value={codigo}
            onChange={(e) => setCodigo(e.target.value)}
            className="font-mono tracking-widest uppercase"
          />
          {paso.codigoInvalido && <Aviso tipo="error">{t('auth.codigoInvalido', { gym: gym.nombre })}</Aviso>}
          <BotonPrincipal type="submit" ocupado={uniendo} textoOcupado={t('auth.enviando')}>
            {t('auth.unirme', { gym: gym.nombre })}
          </BotonPrincipal>
        </form>
        <Button variant="outline" className="h-11 rounded-xl" onClick={salir}>
          {t('auth.otraCuenta')}
        </Button>
      </PantallaAcceso>
    )
  }

  return (
    <PantallaAcceso gym={gym.nombre} titulo={t('errores.generalTitulo')}>
      <Aviso tipo="error">{t('auth.errores.general')}</Aviso>
      <Button variant="outline" className="h-11 rounded-xl" onClick={salir}>
        {t('auth.otraCuenta')}
      </Button>
    </PantallaAcceso>
  )
}
