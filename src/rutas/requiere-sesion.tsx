import { useEffect, useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Link, Navigate, Outlet } from 'react-router'

import { Aviso, PantallaAcceso } from '@/components/formulario'
import { Button, buttonVariants } from '@/components/ui/button'
import { supabase } from '@/lib/supabase'
import { tieneClaveTemporal } from '@/sesion/clave-temporal'
import { useSesion } from '@/sesion/contexto-sesion'
import { MembresiaContext, useMembresia } from '@/sesion/contexto-membresia'
import { cargarMiMembresia, esStaff, type MiMembresia } from '@/sesion/membresia'
import { fechaHoy } from '@/i18n/formato'
import { esFallaDeRed, leerWod } from '@/wod/sin-senal'
import { WodSinSenal } from '@/wod/wod-sin-senal'
import { useGym } from './contexto-gym'
import { rutasAtleta } from './rutas'

/**
 * Las secciones de atleta y admin piden la sesión iniciada y ser miembro del
 * gym. Sin sesión, o sin membresía activa o pendiente, llevan a /{gym}/entrar,
 * que explica qué pasa. Con una contraseña temporal (F1-18), a
 * /{gym}/nueva-clave. Es experiencia, no seguridad: los datos los protege RLS.
 */
export function RequiereSesion() {
  const sesion = useSesion()
  const { slug, nombre } = useGym()

  if (sesion.estado === 'cargando') {
    return <Cargando />
  }
  if (sesion.estado === 'sin-sesion') {
    // F4-08: sin señal, la sesión guardada no se puede renovar; si hay un WOD
    // guardado en el celular (se borra al cerrar sesión), se muestra ese.
    const copia = !navigator.onLine ? leerWod(slug) : null
    if (copia) return <WodSinSenal gym={nombre} copia={copia} hoy={fechaHoy()} />
    return <Navigate to={rutasAtleta.entrar(slug)} replace />
  }
  // F1-18: con una contraseña temporal, primero pone la suya.
  if (tieneClaveTemporal(sesion.sesion)) {
    return <Navigate to={rutasAtleta.nuevaClave(slug)} replace />
  }
  // key: otra cuenta u otro gym vuelven a cargar la membresía desde cero.
  const usuarioId = sesion.sesion.user.id
  return <ConMembresia key={`${slug}:${usuarioId}`} slug={slug} usuarioId={usuarioId} />
}

type Carga =
  | { estado: 'cargando' }
  | { estado: 'lista'; membresia: MiMembresia | null }
  | { estado: 'error'; deRed: boolean }

function ConMembresia({ slug, usuarioId }: { slug: string; usuarioId: string }) {
  const [carga, setCarga] = useState<Carga>({ estado: 'cargando' })

  useEffect(() => {
    let vigente = true
    cargarMiMembresia(slug, usuarioId)
      .then((membresia) => vigente && setCarga({ estado: 'lista', membresia }))
      .catch((e: { message?: string }) => vigente && setCarga({ estado: 'error', deRed: esFallaDeRed(e) }))
    return () => {
      vigente = false
    }
  }, [slug, usuarioId])

  if (carga.estado === 'cargando') {
    return <Cargando />
  }
  if (carga.estado === 'error') {
    if (carga.deRed && leerWod(slug)) return <SinSenal slug={slug} />
    return <ErrorMembresia />
  }
  if (!carga.membresia || carga.membresia.estado === 'inactivo') {
    return <Navigate to={rutasAtleta.entrar(slug)} replace />
  }
  return (
    <MembresiaContext value={carga.membresia}>
      <Outlet />
    </MembresiaContext>
  )
}

/** La sección admin es solo para coach y admin; el atleta ve acceso denegado. */
export function RequiereStaff() {
  const membresia = useMembresia()
  return esStaff(membresia) ? <Outlet /> : <AccesoDenegado />
}

function AccesoDenegado() {
  const { t } = useTranslation()
  const gym = useGym()

  return (
    <PantallaAcceso gym={gym.nombre} titulo={t('auth.sinAccesoTitulo')}>
      <p className="text-muted-foreground">{t('auth.sinAccesoDetalle')}</p>
      <Link
        to={rutasAtleta.inicio(gym.slug)}
        className={buttonVariants({ className: 'h-13 w-full rounded-[14px] text-[15px] font-bold' })}
      >
        {t('auth.irMiInicio')}
      </Link>
    </PantallaAcceso>
  )
}

function ErrorMembresia() {
  const { t } = useTranslation()
  const gym = useGym()

  return (
    <PantallaAcceso gym={gym.nombre} titulo={t('errores.generalTitulo')}>
      <Aviso tipo="error">{t('auth.errores.general')}</Aviso>
      <Button variant="outline" className="h-11 rounded-xl" onClick={() => window.location.reload()}>
        {t('errores.reintentar')}
      </Button>
      <Button variant="ghost" className="h-11 rounded-xl" onClick={() => void supabase.auth.signOut()}>
        {t('auth.otraCuenta')}
      </Button>
    </PantallaAcceso>
  )
}

/** F4-08: sin señal, el WOD guardado en vez del error. */
function SinSenal({ slug }: { slug: string }) {
  const { nombre } = useGym()
  const copia = leerWod(slug)
  return copia ? <WodSinSenal gym={nombre} copia={copia} hoy={fechaHoy()} /> : <ErrorMembresia />
}

const Cargando = () => <div className="min-h-svh" aria-busy="true" />
