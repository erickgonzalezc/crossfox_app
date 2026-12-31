import { Camera, ChevronRight, CreditCard, Database, FileCheck, HeartPulse, Phone, type LucideIcon } from 'lucide-react'
import { useEffect, useRef, useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'

import { Aviso, BotonPrincipal, Campo } from '@/components/formulario'
import { TarjetaInstalar } from '@/components/tarjeta-instalar'
import { Button, buttonVariants } from '@/components/ui/button'
import { supabase } from '@/lib/supabase'
import { borrarFoto, prepararFoto, subirFoto, urlFoto } from '@/perfil/foto'
import { useGym } from '@/rutas/contexto-gym'
import { rutasAtleta } from '@/rutas/rutas'
import { useRutasPerfil } from '@/rutas/rutas-perfil'
import { useSesion } from '@/sesion/contexto-sesion'
import { useMembresia } from '@/sesion/contexto-membresia'

type Datos = { nombre: string; apellidos: string; telefono: string; fechaNacimiento: string }

type Carga =
  | { estado: 'cargando' }
  | { estado: 'listo'; datos: Datos; fotoPath: string | null }
  | { estado: 'error' }

/** /{gym}/profile: el atleta ve y edita sus datos básicos y su foto en este gym. */
export function Perfil() {
  const { t } = useTranslation()
  const gym = useGym()
  const rutasPerfil = useRutasPerfil()
  const membresia = useMembresia()
  const [carga, setCarga] = useState<Carga>({ estado: 'cargando' })

  useEffect(() => {
    let vigente = true
    supabase
      .from('miembros')
      .select('nombre, apellidos, telefono, fecha_nacimiento, foto_path')
      .eq('id', membresia.id)
      .single()
      .then(({ data, error }) => {
        if (!vigente) return
        if (error || !data) {
          setCarga({ estado: 'error' })
          return
        }
        setCarga({
          estado: 'listo',
          fotoPath: data.foto_path,
          datos: {
            nombre: data.nombre,
            apellidos: data.apellidos,
            telefono: data.telefono ?? '',
            fechaNacimiento: data.fecha_nacimiento ?? '',
          },
        })
      })
    return () => {
      vigente = false
    }
  }, [membresia.id])

  return (
    <section className="mx-auto flex w-full max-w-md flex-col gap-5">
      <h1 className="titulo text-[34px]">{t('pantallas.perfil')}</h1>
      {carga.estado === 'cargando' && <div className="h-96" aria-busy="true" />}
      {carga.estado === 'error' && <Aviso tipo="error">{t('perfil.errorCargar')}</Aviso>}
      {carga.estado === 'listo' && (
        <>
          <FotoPerfil fotoInicial={carga.fotoPath} nombre={carga.datos.nombre} />
          <TarjetaInstalar />
          <EnlaceSeccion
            a={rutasAtleta.pagos(gym.slug)}
            icono={CreditCard}
            titulo={t('pantallas.pagos')}
            resumen={t('miPlan.resumenPerfil')}
          />
          <EnlaceSeccion
            a={rutasPerfil.salud}
            icono={HeartPulse}
            titulo={t('salud.titulo')}
            resumen={t('salud.resumen')}
          />
          <EnlaceSeccion
            a={rutasPerfil.contactos}
            icono={Phone}
            titulo={t('contactos.titulo')}
            resumen={t('contactos.resumen')}
          />
          <EnlaceSeccion
            a={rutasPerfil.consentimientos}
            icono={FileCheck}
            titulo={t('consentimientos.titulo')}
            resumen={t('consentimientos.resumen')}
          />
          <EnlaceSeccion
            a={rutasPerfil.misDatos}
            icono={Database}
            titulo={t('misDatos.titulo')}
            resumen={t('misDatos.resumen')}
          />
          <FormularioPerfil inicial={carga.datos} />
        </>
      )}
    </section>
  )
}

function EnlaceSeccion({ a, icono: Icono, titulo, resumen }: { a: string; icono: LucideIcon; titulo: string; resumen: string }) {
  return (
    <Link to={a} className="flex items-center gap-3 rounded-2xl border bg-card p-4 hover:bg-elevada">
      <Icono className="size-6 shrink-0 text-primary" aria-hidden />
      <span className="flex flex-1 flex-col">
        <span className="font-semibold">{titulo}</span>
        <span className="text-sm text-muted-foreground">{resumen}</span>
      </span>
      <ChevronRight className="size-5 text-muted-foreground" aria-hidden />
    </Link>
  )
}

function FotoPerfil({ fotoInicial, nombre }: { fotoInicial: string | null; nombre: string }) {
  const { t } = useTranslation()
  const membresia = useMembresia()
  const entrada = useRef<HTMLInputElement>(null)
  const [fotoPath, setFotoPath] = useState(fotoInicial)
  const [url, setUrl] = useState<string | null>(null)
  const [subiendo, setSubiendo] = useState(false)
  const [error, setError] = useState(false)

  useEffect(() => {
    let vigente = true
    if (fotoPath) void urlFoto(fotoPath).then((u) => vigente && setUrl(u))
    return () => {
      vigente = false
    }
  }, [fotoPath])

  async function elegir(archivo: File | undefined) {
    if (!archivo) return
    setSubiendo(true)
    setError(false)
    try {
      const foto = await prepararFoto(archivo)
      const ruta = await subirFoto(membresia.gymId, membresia.id, foto)
      const { error } = await supabase.from('miembros').update({ foto_path: ruta }).eq('id', membresia.id)
      if (error) {
        await borrarFoto(ruta)
        throw error
      }
      if (fotoPath) void borrarFoto(fotoPath) // la anterior ya no se usa
      setFotoPath(ruta)
    } catch {
      setError(true)
    } finally {
      setSubiendo(false)
      if (entrada.current) entrada.current.value = ''
    }
  }

  const inicial = nombre.trim().charAt(0).toUpperCase() || '?'

  return (
    <div className="flex flex-col items-center gap-3">
      <div className="relative">
        {url ? (
          <img src={url} alt={t('perfil.foto')} className="size-28 rounded-full object-cover" />
        ) : (
          <span
            aria-hidden
            className="titulo flex size-28 items-center justify-center rounded-full bg-elevada text-5xl text-muted-foreground"
          >
            {inicial}
          </span>
        )}
        <button
          type="button"
          onClick={() => entrada.current?.click()}
          disabled={subiendo}
          aria-label={t('perfil.cambiarFoto')}
          title={t('perfil.cambiarFoto')}
          className="absolute -right-1 -bottom-1 flex size-11 items-center justify-center rounded-full border-4 border-background bg-primary text-primary-foreground disabled:opacity-60"
        >
          <Camera className="size-5" aria-hidden />
        </button>
      </div>
      <input
        ref={entrada}
        type="file"
        accept="image/*"
        className="sr-only"
        tabIndex={-1}
        aria-hidden
        onChange={(e) => void elegir(e.target.files?.[0])}
      />
      {subiendo && (
        <p role="status" className="text-sm text-muted-foreground">
          {t('perfil.subiendoFoto')}
        </p>
      )}
      {error && <Aviso tipo="error">{t('perfil.errorFoto')}</Aviso>}
    </div>
  )
}

function FormularioPerfil({ inicial }: { inicial: Datos }) {
  const { t } = useTranslation()
  const gym = useGym()
  const membresia = useMembresia()
  const sesion = useSesion()
  const correo = sesion.estado === 'con-sesion' ? (sesion.sesion.user.email ?? '') : ''
  const [datos, setDatos] = useState(inicial)
  const [guardando, setGuardando] = useState(false)
  const [aviso, setAviso] = useState<'guardado' | 'error' | null>(null)
  const [hoy] = useState(() => new Date().toLocaleDateString('en-CA')) // AAAA-MM-DD en la hora local

  const cambiar = (campo: keyof Datos) => (e: { target: { value: string } }) => {
    setDatos({ ...datos, [campo]: e.target.value })
    setAviso(null)
  }

  async function guardar(evento: FormEvent) {
    evento.preventDefault()
    setGuardando(true)
    setAviso(null)
    const { error } = await supabase
      .from('miembros')
      .update({
        nombre: datos.nombre.trim(),
        apellidos: datos.apellidos.trim(),
        telefono: datos.telefono.trim() || null,
        fecha_nacimiento: datos.fechaNacimiento || null,
      })
      .eq('id', membresia.id)
    setAviso(error ? 'error' : 'guardado')
    setGuardando(false)
  }

  return (
    <form onSubmit={guardar} className="flex flex-col gap-4 rounded-2xl border bg-card p-5">
      <Campo etiqueta={t('auth.correo')} value={correo} readOnly disabled className="opacity-70" />
      <Campo
        etiqueta={t('auth.nombre')}
        autoComplete="given-name"
        required
        maxLength={80}
        value={datos.nombre}
        onChange={cambiar('nombre')}
      />
      <Campo
        etiqueta={t('auth.apellidos')}
        autoComplete="family-name"
        maxLength={80}
        value={datos.apellidos}
        onChange={cambiar('apellidos')}
      />
      <Campo
        etiqueta={t('perfil.telefono')}
        type="tel"
        autoComplete="tel"
        inputMode="tel"
        maxLength={30}
        value={datos.telefono}
        onChange={cambiar('telefono')}
      />
      <Campo
        etiqueta={t('perfil.fechaNacimiento')}
        type="date"
        autoComplete="bday"
        min="1900-01-02"
        max={hoy}
        value={datos.fechaNacimiento}
        onChange={cambiar('fechaNacimiento')}
      />
      {aviso === 'guardado' && <Aviso tipo="ok">{t('perfil.guardado')}</Aviso>}
      {aviso === 'error' && <Aviso tipo="error">{t('perfil.errorGuardar')}</Aviso>}
      <BotonPrincipal type="submit" ocupado={guardando} textoOcupado={t('auth.enviando')}>
        {t('perfil.guardar')}
      </BotonPrincipal>
      <Link to={rutasAtleta.nuevaClave(gym.slug)} className={buttonVariants({ variant: 'outline', className: 'h-11 rounded-xl' })}>
        {t('auth.cambiarClave')}
      </Link>
      <Button type="button" variant="ghost" className="h-11 rounded-xl" onClick={() => void supabase.auth.signOut()}>
        {t('auth.salir')}
      </Button>
    </form>
  )
}
