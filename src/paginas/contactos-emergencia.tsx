import { ChevronLeft, Pencil, Phone, Plus, Trash2 } from 'lucide-react'
import { useEffect, useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'

import { Aviso, BotonPrincipal, Campo } from '@/components/formulario'
import { Button } from '@/components/ui/button'
import { supabase } from '@/lib/supabase'
import { useGym } from '@/rutas/contexto-gym'
import { useRutasPerfil } from '@/rutas/rutas-perfil'
import { useMembresia } from '@/sesion/contexto-membresia'

const MAXIMO = 3

type Contacto = { id: string; nombre: string; parentesco: string; telefono: string }
type Datos = Omit<Contacto, 'id'>

const VACIO: Datos = { nombre: '', parentesco: '', telefono: '' }

type Carga = { estado: 'cargando' } | { estado: 'listo'; contactos: Contacto[] } | { estado: 'error' }

/**
 * /{gym}/profile/emergency-contacts: los contactos de emergencia del atleta, de 1 a 3.
 * Sin al menos uno el perfil no queda completo (F1-07).
 */
export function ContactosEmergencia() {
  const { t } = useTranslation()
  const gym = useGym()
  const rutasPerfil = useRutasPerfil()
  const membresia = useMembresia()
  const [carga, setCarga] = useState<Carga>({ estado: 'cargando' })
  const [editando, setEditando] = useState<string | 'nuevo' | null>(null)
  const [recargas, setRecargas] = useState(0)

  useEffect(() => {
    let vigente = true
    supabase
      .from('contactos_emergencia')
      .select('id, nombre, parentesco, telefono')
      .eq('miembro_id', membresia.id)
      .order('creado_en')
      .then(({ data, error }) => {
        if (!vigente) return
        setCarga(error ? { estado: 'error' } : { estado: 'listo', contactos: data })
      })
    return () => {
      vigente = false
    }
  }, [membresia.id, recargas])

  const listo = () => {
    setEditando(null)
    setRecargas((r) => r + 1)
  }

  return (
    <section className="mx-auto flex w-full max-w-md flex-col gap-5">
      <Link
        to={rutasPerfil.perfil}
        className="-mb-2 flex items-center gap-1 self-start text-sm font-semibold text-muted-foreground hover:text-foreground"
      >
        <ChevronLeft className="size-4" aria-hidden />
        {t('pantallas.perfil')}
      </Link>
      <h1 className="titulo text-[34px]">{t('contactos.titulo')}</h1>
      <p className="text-sm text-muted-foreground">{t('contactos.detalle', { gym: gym.nombre })}</p>

      {carga.estado === 'cargando' && <div className="h-40" aria-busy="true" />}
      {carga.estado === 'error' && <Aviso tipo="error">{t('contactos.errorCargar')}</Aviso>}
      {carga.estado === 'listo' && (
        <>
          {carga.contactos.length === 0 && editando === null && (
            <Aviso tipo="error">{t('contactos.ninguno')}</Aviso>
          )}
          {carga.contactos.map((contacto) =>
            editando === contacto.id ? (
              <FormularioContacto key={contacto.id} contacto={contacto} alTerminar={listo} alCancelar={() => setEditando(null)} />
            ) : (
              <TarjetaContacto
                key={contacto.id}
                contacto={contacto}
                alEditar={() => setEditando(contacto.id)}
                alBorrar={listo}
              />
            ),
          )}
          {editando === 'nuevo' && <FormularioContacto alTerminar={listo} alCancelar={() => setEditando(null)} />}
          {editando === null && carga.contactos.length < MAXIMO && (
            <Button variant="outline" className="h-12 rounded-xl" onClick={() => setEditando('nuevo')}>
              <Plus aria-hidden />
              {t('contactos.agregar')}
            </Button>
          )}
          <p className="text-xs text-muted-foreground">{t('contactos.maximo', { maximo: MAXIMO })}</p>
        </>
      )}
    </section>
  )
}

function TarjetaContacto({
  contacto,
  alEditar,
  alBorrar,
}: {
  contacto: Contacto
  alEditar: () => void
  alBorrar: () => void
}) {
  const { t } = useTranslation()
  const [confirmando, setConfirmando] = useState(false)
  const [error, setError] = useState(false)

  async function borrar() {
    const { error } = await supabase.from('contactos_emergencia').delete().eq('id', contacto.id)
    if (error) setError(true)
    else alBorrar()
  }

  return (
    <article className="flex flex-col gap-3 rounded-2xl border bg-card p-4">
      <div className="flex items-start gap-3">
        <Phone className="mt-1 size-5 shrink-0 text-primary" aria-hidden />
        <div className="flex flex-1 flex-col">
          <span className="font-semibold">{contacto.nombre}</span>
          {contacto.parentesco && <span className="text-sm text-muted-foreground">{contacto.parentesco}</span>}
          <a href={`tel:${contacto.telefono.replace(/[^\d+]/g, '')}`} className="text-sm text-primary">
            {contacto.telefono}
          </a>
        </div>
        <button
          type="button"
          onClick={alEditar}
          aria-label={t('contactos.editar', { nombre: contacto.nombre })}
          className="flex size-11 items-center justify-center rounded-xl text-muted-foreground hover:text-foreground"
        >
          <Pencil className="size-5" aria-hidden />
        </button>
        <button
          type="button"
          onClick={() => setConfirmando(true)}
          aria-label={t('contactos.borrar', { nombre: contacto.nombre })}
          className="flex size-11 items-center justify-center rounded-xl text-muted-foreground hover:text-destructive"
        >
          <Trash2 className="size-5" aria-hidden />
        </button>
      </div>
      {confirmando && (
        <div className="flex gap-2">
          <Button variant="destructive" className="h-11 rounded-xl" onClick={() => void borrar()}>
            {t('contactos.borrarSi')}
          </Button>
          <Button variant="ghost" className="h-11 rounded-xl" onClick={() => setConfirmando(false)}>
            {t('enlaceRegistro.cancelar')}
          </Button>
        </div>
      )}
      {error && <Aviso tipo="error">{t('contactos.error')}</Aviso>}
    </article>
  )
}

function FormularioContacto({
  contacto,
  alTerminar,
  alCancelar,
}: {
  contacto?: Contacto
  alTerminar: () => void
  alCancelar: () => void
}) {
  const { t } = useTranslation()
  const membresia = useMembresia()
  const [datos, setDatos] = useState<Datos>(contacto ?? VACIO)
  const [guardando, setGuardando] = useState(false)
  const [error, setError] = useState(false)

  const cambiar = (campo: keyof Datos) => (e: { target: { value: string } }) => setDatos({ ...datos, [campo]: e.target.value })

  async function guardar(evento: FormEvent) {
    evento.preventDefault()
    setGuardando(true)
    setError(false)
    const fila = { nombre: datos.nombre.trim(), parentesco: datos.parentesco.trim(), telefono: datos.telefono.trim() }
    const { error } = contacto
      ? await supabase.from('contactos_emergencia').update(fila).eq('id', contacto.id)
      : await supabase.from('contactos_emergencia').insert({ ...fila, gym_id: membresia.gymId, miembro_id: membresia.id })
    setGuardando(false)
    if (error) setError(true)
    else alTerminar()
  }

  return (
    <form onSubmit={guardar} className="flex flex-col gap-4 rounded-2xl border bg-card p-5">
      <Campo
        etiqueta={t('contactos.nombre')}
        autoComplete="off"
        required
        minLength={2}
        maxLength={80}
        value={datos.nombre}
        onChange={cambiar('nombre')}
      />
      <Campo
        etiqueta={t('contactos.parentesco')}
        placeholder={t('contactos.parentescoEjemplo')}
        autoComplete="off"
        maxLength={40}
        value={datos.parentesco}
        onChange={cambiar('parentesco')}
      />
      <Campo
        etiqueta={t('contactos.telefono')}
        type="tel"
        inputMode="tel"
        autoComplete="off"
        required
        pattern="\+?[0-9 \(\)\-]{6,30}"
        title={t('contactos.telefonoAyuda')}
        placeholder="8888-8888"
        value={datos.telefono}
        onChange={cambiar('telefono')}
      />
      {error && <Aviso tipo="error">{t('contactos.error')}</Aviso>}
      <BotonPrincipal type="submit" ocupado={guardando} textoOcupado={t('auth.enviando')}>
        {t('contactos.guardar')}
      </BotonPrincipal>
      <Button type="button" variant="ghost" className="h-11 rounded-xl" onClick={alCancelar}>
        {t('enlaceRegistro.cancelar')}
      </Button>
    </form>
  )
}
