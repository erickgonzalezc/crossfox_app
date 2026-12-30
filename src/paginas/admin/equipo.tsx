import { Check, ChevronDown, Copy, KeyRound, Share2, UserPlus, X } from 'lucide-react'
import { useEffect, useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'

import { Aviso, BotonPrincipal, Campo } from '@/components/formulario'
import { Button } from '@/components/ui/button'
import { fechaHoy, formatearDia, formatearFecha } from '@/i18n/formato'
import { supabase } from '@/lib/supabase'
import { cn } from '@/lib/utils'
import { useGym } from '@/rutas/contexto-gym'
import { rutasAtleta } from '@/rutas/rutas'
import { useMembresia } from '@/sesion/contexto-membresia'

import { ClaveTemporal } from './clave-temporal'
import { ChipEstado, MembresiaMiembro } from './membresia-miembro'
import { useMembresiasDelGym, type DatosMembresias } from './membresias-del-gym'

type Rol = 'admin' | 'coach' | 'atleta'
type Estado = 'pendiente' | 'activo' | 'inactivo'
const ROLES: Rol[] = ['coach', 'admin', 'atleta']
const ESTADOS: Estado[] = ['pendiente', 'activo', 'inactivo']

type Miembro = {
  id: string
  nombre: string
  apellidos: string
  correo: string
  roles: Rol[]
  estado: Estado
  creado_en: string
  /** F1-18: tiene una contraseña temporal que todavía no cambió. */
  clave_temporal_en: string | null
}
type Orden = 'nombre' | 'recientes'
const ORDENES: Orden[] = ['nombre', 'recientes']

const nombreCompleto = (m: Miembro) => `${m.nombre} ${m.apellidos}`.trim()

/** Sin tildes ni mayúsculas, para que "maria" encuentre a "María". */
const normalizar = (texto: string) =>
  texto
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase()

function ordenar(miembros: Miembro[], orden: Orden): Miembro[] {
  const porNombre = (a: Miembro, b: Miembro) => nombreCompleto(a).localeCompare(nombreCompleto(b), 'es')
  return [...miembros].sort((a, b) => {
    if (orden === 'recientes') return b.creado_en.localeCompare(a.creado_en)
    return porNombre(a, b)
  })
}
type InvitacionFila = {
  id: string
  correo: string
  roles: Rol[]
  expira_en: string
  aceptada_en: string | null
  anulada_en: string | null
}

/**
 * /{gym}/admin/equipo (F1-04): el admin invita coaches por enlace y cambia
 * los roles y el estado de los miembros. Solo para el rol admin.
 * F6-14: los miembros van primero; invitar se abre con un botón y las
 * penalizaciones viven en Gestión.
 */
export function Equipo() {
  const { t } = useTranslation()
  const membresia = useMembresia()
  const [recargas, setRecargas] = useState(0)
  const [invitando, setInvitando] = useState(false)
  const recargar = () => setRecargas((r) => r + 1)

  if (!membresia.roles.includes('admin')) {
    return <Aviso tipo="error">{t('equipo.soloAdmin')}</Aviso>
  }

  return (
    <div className="flex max-w-2xl flex-col gap-6">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <h1 className="titulo text-[34px]">{t('pantallas.equipo')}</h1>
        <Button
          variant={invitando ? 'ghost' : 'outline'}
          className="h-11 rounded-xl"
          aria-expanded={invitando}
          onClick={() => setInvitando(!invitando)}
        >
          {invitando ? <X aria-hidden /> : <UserPlus aria-hidden />}
          {t(invitando ? 'equipo.invitarCerrar' : 'equipo.invitarBoton')}
        </Button>
      </div>
      {invitando && (
        <>
          <Invitar alCrear={recargar} />
          <Invitaciones recargas={recargas} alCambiar={recargar} />
        </>
      )}
      <Miembros recargas={recargas} alCambiar={recargar} />
    </div>
  )
}

function Invitar({ alCrear }: { alCrear: () => void }) {
  const { t } = useTranslation()
  const gym = useGym()
  const { gymId } = useMembresia()
  const [correo, setCorreo] = useState('')
  const [roles, setRoles] = useState<Rol[]>(['coach', 'atleta'])
  const [ocupado, setOcupado] = useState(false)
  const [error, setError] = useState(false)
  const [enlace, setEnlace] = useState<{ url: string; correo: string } | null>(null)
  const [copiado, setCopiado] = useState(false)

  const alternar = (rol: Rol) => setRoles(roles.includes(rol) ? roles.filter((r) => r !== rol) : [...roles, rol])

  async function crear(evento: FormEvent) {
    evento.preventDefault()
    setOcupado(true)
    setError(false)
    const destino = correo.trim().toLowerCase()
    const { data, error } = await supabase.rpc('crear_invitacion', { p_gym_id: gymId, p_correo: destino, p_roles: roles })
    setOcupado(false)
    if (error) {
      setError(true)
      return
    }
    setEnlace({ url: `${window.location.origin}${rutasAtleta.invitacion(gym.slug, data)}`, correo: destino })
    setCorreo('')
    setCopiado(false)
    alCrear()
  }

  async function copiar() {
    if (!enlace) return
    await navigator.clipboard.writeText(enlace.url).then(() => setCopiado(true), () => setError(true))
  }

  return (
    <section className="flex flex-col gap-4 rounded-2xl border bg-card p-5">
      <div className="flex flex-col gap-1">
        <h2 className="titulo text-2xl">{t('equipo.invitarTitulo')}</h2>
        <p className="text-sm text-muted-foreground">{t('equipo.invitarDetalle')}</p>
      </div>

      <form onSubmit={crear} className="flex flex-col gap-4">
        <Campo
          etiqueta={t('auth.correo')}
          type="email"
          inputMode="email"
          autoComplete="off"
          required
          value={correo}
          onChange={(e) => setCorreo(e.target.value)}
        />
        <fieldset className="flex flex-col gap-2">
          <legend className="mb-1.5 text-sm font-semibold">{t('equipo.rolesTitulo')}</legend>
          {ROLES.map((rol) => (
            <label key={rol} className="flex items-start gap-3 text-sm">
              <input
                type="checkbox"
                checked={roles.includes(rol)}
                onChange={() => alternar(rol)}
                className="mt-0.5 size-5 shrink-0 accent-primary"
              />
              <span>
                <span className="font-semibold">{t(`equipo.roles.${rol}`)}</span>
                <span className="block text-muted-foreground">{t(`equipo.rolesAyuda.${rol}`)}</span>
              </span>
            </label>
          ))}
        </fieldset>
        {error && <Aviso tipo="error">{t('equipo.error')}</Aviso>}
        <BotonPrincipal type="submit" disabled={roles.length === 0} ocupado={ocupado} textoOcupado={t('auth.enviando')}>
          <UserPlus aria-hidden />
          {t('equipo.crearEnlace')}
        </BotonPrincipal>
      </form>

      {enlace && (
        <div className="flex flex-col gap-3 rounded-xl border border-exito p-4">
          <p className="text-sm">{t('equipo.enlaceListo', { correo: enlace.correo })}</p>
          <span className="text-sm break-all text-muted-foreground">{enlace.url}</span>
          <div className="flex flex-wrap gap-2">
            <Button className="h-11 rounded-xl font-bold" onClick={() => void copiar()}>
              {copiado ? <Check aria-hidden /> : <Copy aria-hidden />}
              {t(copiado ? 'enlaceRegistro.copiado' : 'enlaceRegistro.copiar')}
            </Button>
            {typeof navigator.share === 'function' && (
              <Button
                variant="outline"
                className="h-11 rounded-xl"
                onClick={() => navigator.share({ title: gym.nombre, url: enlace.url }).catch(() => {})}
              >
                <Share2 aria-hidden />
                {t('enlaceRegistro.compartir')}
              </Button>
            )}
          </div>
          <p className="text-xs text-muted-foreground">{t('equipo.enlaceUnaVez')}</p>
        </div>
      )}
    </section>
  )
}

function Invitaciones({ recargas, alCambiar }: { recargas: number; alCambiar: () => void }) {
  const { t } = useTranslation()
  const { gymId } = useMembresia()
  const [filas, setFilas] = useState<InvitacionFila[] | null>(null)

  useEffect(() => {
    let vigente = true
    supabase
      .from('invitaciones')
      .select('id, correo, roles, expira_en, aceptada_en, anulada_en')
      .eq('gym_id', gymId)
      .order('creada_en', { ascending: false })
      .limit(20)
      .then(({ data }) => vigente && setFilas((data ?? []) as InvitacionFila[]))
    return () => {
      vigente = false
    }
  }, [gymId, recargas])

  if (!filas || filas.length === 0) return null

  const estadoDe = (i: InvitacionFila) =>
    i.aceptada_en ? 'aceptada' : i.anulada_en ? 'anulada' : new Date(i.expira_en) < new Date() ? 'vencida' : 'abierta'

  async function anular(id: string) {
    await supabase.rpc('anular_invitacion', { p_invitacion_id: id })
    alCambiar()
  }

  return (
    <section className="flex flex-col gap-3 rounded-2xl border bg-card p-5">
      <h2 className="titulo text-2xl">{t('equipo.invitacionesTitulo')}</h2>
      <ul className="flex flex-col divide-y">
        {filas.map((i) => {
          const estado = estadoDe(i)
          return (
            <li key={i.id} className="flex flex-wrap items-center gap-x-3 gap-y-1 py-3">
              <span className="flex-1 text-sm">
                <span className="block font-semibold break-all">{i.correo}</span>
                <span className="text-muted-foreground">
                  {i.roles.map((r) => t(`equipo.roles.${r}`)).join(', ')} ·{' '}
                  {estado === 'abierta'
                    ? t('equipo.venceEl', { fecha: formatearFecha(new Date(i.expira_en)) })
                    : t(`equipo.estadoInvitacion.${estado}`)}
                </span>
              </span>
              {estado === 'abierta' && (
                <Button variant="ghost" className="h-10 rounded-xl" onClick={() => void anular(i.id)}>
                  {t('equipo.anular')}
                </Button>
              )}
            </li>
          )
        })}
      </ul>
    </section>
  )
}

function Miembros({ recargas, alCambiar }: { recargas: number; alCambiar: () => void }) {
  const { t } = useTranslation()
  const { gymId } = useMembresia()
  const [miembros, setMiembros] = useState<Miembro[] | null>(null)
  const [busqueda, setBusqueda] = useState('')
  const [orden, setOrden] = useState<Orden>('nombre')
  // Sin elegir, abre en Pendientes si hay alguno: es lo primero que hay que atender.
  const [pestana, setPestana] = useState<Estado | null>(null)
  // Una fila abierta a la vez; vive aquí para que siga abierta al recargar.
  const [abierto, setAbierto] = useState<string | null>(null)
  const datos = useMembresiasDelGym(recargas)

  useEffect(() => {
    let vigente = true
    // El correo vive en auth.users: solo el admin lo ve, con esta función.
    supabase
      .rpc('miembros_con_correo', { p_gym_id: gymId })
      .then(({ data }) => vigente && setMiembros((data ?? []) as Miembro[]))
    return () => {
      vigente = false
    }
  }, [gymId, recargas])

  const termino = normalizar(busqueda.trim())
  const coinciden = (miembros ?? []).filter(
    (m) => !termino || normalizar(`${nombreCompleto(m)} ${m.correo}`).includes(termino),
  )
  // Las pestañas cuentan lo que coincide con la búsqueda: así se ve dónde está cada resultado.
  const cuenta = (estado: Estado) => coinciden.filter((m) => m.estado === estado).length
  const actual: Estado = pestana ?? (miembros?.some((m) => m.estado === 'pendiente') ? 'pendiente' : 'activo')
  const visibles = ordenar(
    coinciden.filter((m) => m.estado === actual),
    orden,
  )

  return (
    <section className="flex flex-col gap-3 rounded-2xl border bg-card p-5">
      <div className="flex flex-col gap-1">
        <h2 className="titulo text-2xl">{t('equipo.miembrosTitulo')}</h2>
        <p className="text-sm text-muted-foreground">{t('equipo.miembrosDetalle')}</p>
      </div>

      <div className="grid grid-cols-3 gap-2" role="group" aria-label={t('equipo.filtroEstado')}>
        {ESTADOS.map((e) => (
          <button
            key={e}
            type="button"
            aria-pressed={actual === e}
            onClick={() => setPestana(e)}
            className={cn(
              'h-10 rounded-full border px-2 text-sm font-semibold',
              actual === e ? 'border-primary bg-primary text-primary-foreground' : 'text-muted-foreground',
            )}
          >
            {t(`equipo.cuenta.${e}`, { count: cuenta(e) })}
          </button>
        ))}
      </div>

      <div className="flex flex-col gap-3 sm:flex-row">
        <div className="flex-1">
          <Campo
            etiqueta={t('equipo.buscar')}
            type="search"
            placeholder={t('equipo.buscarEjemplo')}
            autoComplete="off"
            value={busqueda}
            onChange={(e) => setBusqueda(e.target.value)}
          />
        </div>
        <label className="flex flex-col gap-1.5 text-sm font-semibold">
          {t('equipo.ordenar')}
          <select
            value={orden}
            onChange={(e) => setOrden(e.target.value as Orden)}
            className="h-11 rounded-[10px] border bg-background px-3 text-[15px] font-normal"
          >
            {ORDENES.map((o) => (
              <option key={o} value={o}>
                {t(`equipo.ordenes.${o}`)}
              </option>
            ))}
          </select>
        </label>
      </div>

      {miembros === null && <div className="h-24" aria-busy="true" />}
      {miembros && visibles.length === 0 && (
        <p className="py-3 text-sm text-muted-foreground">
          {termino ? t('equipo.sinResultados', { busqueda: busqueda.trim() }) : t(`equipo.nadie.${actual}`)}
        </p>
      )}
      <ul className="flex flex-col divide-y">
        {visibles.map((m) => (
          // La clave incluye el estado: asignar un plan activa la cuenta y la fila se rehace.
          <FilaMiembro
            key={`${m.id}:${m.estado}`}
            miembro={m}
            datos={datos}
            abierta={abierto === m.id}
            alAlternar={() => setAbierto(abierto === m.id ? null : m.id)}
            alCambiar={alCambiar}
          />
        ))}
      </ul>
    </section>
  )
}

function FilaMiembro({
  miembro,
  datos,
  abierta,
  alAlternar,
  alCambiar,
}: {
  miembro: Miembro
  datos: DatosMembresias
  abierta: boolean
  alAlternar: () => void
  alCambiar: () => void
}) {
  const { t } = useTranslation()
  const [roles, setRoles] = useState(miembro.roles)
  const [estado, setEstado] = useState(miembro.estado)
  const [guardado, setGuardado] = useState({ roles: miembro.roles, estado: miembro.estado })
  const [aviso, setAviso] = useState<'ok' | 'error' | 'sinAdmin' | null>(null)
  const cambio = estado !== guardado.estado || [...roles].sort().join() !== [...guardado.roles].sort().join()

  const alternar = (rol: Rol) => {
    setRoles(roles.includes(rol) ? roles.filter((r) => r !== rol) : [...roles, rol])
    setAviso(null)
  }

  async function guardar() {
    const { error } = await supabase.rpc('asignar_roles', { p_miembro_id: miembro.id, p_roles: roles, p_estado: estado })
    if (error) {
      setAviso(error.code === '23514' && roles.length > 0 ? 'sinAdmin' : 'error')
      return
    }
    setGuardado({ roles, estado })
    setAviso('ok')
  }

  const nombre = nombreCompleto(miembro) || t('equipo.sinNombre')
  const panel = `miembro-${miembro.id}`
  const estadoPlan = datos.estados[miembro.id]

  return (
    <li className="flex flex-col gap-2 py-2">
      {/* F6-14: cerrada, solo lo necesario para encontrar a alguien. */}
      <button
        type="button"
        aria-expanded={abierta}
        aria-controls={panel}
        onClick={alAlternar}
        className="flex w-full items-center gap-3 rounded-xl py-1.5 text-left"
      >
        <span className="flex min-w-0 flex-1 flex-col">
          <span className="truncate font-semibold">{nombre}</span>
          <span className="truncate text-sm text-muted-foreground">
            <ResumenPlan miembroId={miembro.id} datos={datos} />
          </span>
        </span>
        {miembro.clave_temporal_en && (
          <KeyRound className="size-4 shrink-0 text-alerta" aria-label={t('claveTemporal.sinCambiar')} />
        )}
        {estadoPlan && <ChipEstado estado={estadoPlan} />}
        <ChevronDown
          className={cn('size-5 shrink-0 text-muted-foreground transition-transform', abierta && 'rotate-180')}
          aria-hidden
        />
      </button>

      {abierta && (
        <div id={panel} className="flex flex-col gap-2 pb-2">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <span className="min-w-0 text-sm break-all text-muted-foreground">{miembro.correo}</span>
            <select
              value={estado}
              onChange={(e) => {
                setEstado(e.target.value as Estado)
                setAviso(null)
              }}
              aria-label={t('equipo.estadoDe', { nombre })}
              className="h-10 rounded-[10px] border bg-background px-2 text-sm"
            >
              {ESTADOS.map((e) => (
                <option key={e} value={e}>
                  {t(`equipo.estados.${e}`)}
                </option>
              ))}
            </select>
          </div>
          <div className="flex flex-wrap gap-2" role="group" aria-label={t('equipo.rolesDe', { nombre })}>
            {ROLES.map((rol) => (
              <button
                key={rol}
                type="button"
                aria-pressed={roles.includes(rol)}
                onClick={() => alternar(rol)}
                className={cn(
                  'h-9 rounded-full border px-3 text-sm',
                  roles.includes(rol) ? 'border-primary bg-primary text-primary-foreground' : 'text-muted-foreground',
                )}
              >
                {t(`equipo.roles.${rol}`)}
              </button>
            ))}
            {cambio && (
              <Button className="h-9 rounded-full" disabled={roles.length === 0} onClick={() => void guardar()}>
                {t('equipo.guardar')}
              </Button>
            )}
          </div>
          <MembresiaMiembro
            miembroId={miembro.id}
            inactivo={guardado.estado === 'inactivo'}
            datos={datos}
            alCambiar={alCambiar}
          />
          {/* Para un admin no: la base lo rechaza (F1-18). */}
          {!guardado.roles.includes('admin') && (
            <ClaveTemporal
              miembroId={miembro.id}
              nombre={nombre}
              pendiente={miembro.clave_temporal_en !== null}
              alCambiar={alCambiar}
            />
          )}
          {aviso === 'ok' && <p className="text-sm text-exito">{t('equipo.guardado')}</p>}
          {aviso === 'sinAdmin' && <Aviso tipo="error">{t('equipo.sinAdmin')}</Aviso>}
          {aviso === 'error' && <Aviso tipo="error">{t('equipo.error')}</Aviso>}
        </div>
      )}
    </li>
  )
}

/** El plan de hoy en una línea: nombre y hasta cuándo, cuándo venció o "sin plan". */
function ResumenPlan({ miembroId, datos }: { miembroId: string; datos: DatosMembresias }) {
  const { t } = useTranslation()
  const [hoy] = useState(fechaHoy)
  const propias = datos.membresias.filter((m) => m.miembro_id === miembroId)
  const actual = propias.find((m) => m.inicio <= hoy && hoy <= m.fin)
  if (actual) return `${actual.plan_nombre} · ${t('membresia.hasta', { fecha: formatearDia(actual.fin) })}`
  const ultima = propias.filter((m) => m.fin < hoy).at(-1)
  return ultima ? t('membresia.vencio', { fecha: formatearDia(ultima.fin) }) : t('membresia.sinPlan')
}
