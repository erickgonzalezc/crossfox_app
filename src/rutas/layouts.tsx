import {
  CalendarDays,
  ClipboardList,
  CreditCard,
  Dumbbell,
  House,
  LogOut,
  LayoutDashboard,
  Smartphone,
  Megaphone,
  Tags,
  User,
  UserCog,
  Users,
  Weight,
  type LucideIcon,
} from 'lucide-react'
import { useEffect } from 'react'
import { useTranslation } from 'react-i18next'
import { Link, NavLink, Outlet } from 'react-router'

import { SelectorIdioma } from '@/i18n/selector-idioma'
import type es from '@/i18n/textos/es.json'
import { supabase } from '@/lib/supabase'
import { cn } from '@/lib/utils'
import { useMembresia } from '@/sesion/contexto-membresia'
import { esStaff } from '@/sesion/membresia'
import { fechaHoy } from '@/i18n/formato'
import { guardarWod } from '@/wod/sin-senal'
import { cargarWodDelDia } from '@/wod/wod-del-dia'
import { useGym } from './contexto-gym'
import { rutasAdmin, rutasAtleta } from './rutas'

type Enlace = { a: string; texto: keyof typeof es.nav; icono: LucideIcon; exacto?: boolean }

/** Sección del atleta: contenido arriba y navegación fija abajo, pensada para el celular. */
export function LayoutAtleta() {
  const { slug } = useGym()
  const membresia = useMembresia()
  const staff = esStaff(membresia)
  const { gymId, id: miembroId } = membresia

  // F4-08: al entrar con señal se guarda el WOD de hoy, para abrirlo después
  // sin señal aunque el atleta no haya pasado por la pantalla del WOD.
  useEffect(() => {
    if (!navigator.onLine) return
    cargarWodDelDia(gymId, miembroId, fechaHoy())
      .then((d) => guardarWod(slug, d))
      .catch(() => {})
  }, [gymId, miembroId, slug])

  const enlaces: Enlace[] = [
    { a: rutasAtleta.inicio(slug), texto: 'inicio', icono: House, exacto: true },
    { a: rutasAtleta.reservas(slug), texto: 'reservas', icono: CalendarDays },
    { a: rutasAtleta.wod(slug), texto: 'wod', icono: Dumbbell },
    { a: rutasAtleta.muro(slug), texto: 'muro', icono: Megaphone },
    { a: rutasAtleta.perfil(slug), texto: 'perfil', icono: User },
  ]

  return (
    <div className="flex min-h-svh flex-col">
      <EncabezadoGym
        cambiarVista={staff ? { a: rutasAdmin.panel(slug), texto: 'irAdmin', icono: LayoutDashboard } : undefined}
      />
      <main className="flex-1 px-5 pt-1 pb-24">
        <Outlet />
      </main>
      <Navegacion enlaces={enlaces} className="fixed inset-x-0 bottom-0 h-[72px] items-center" />
    </div>
  )
}

/**
 * Sección de coach y admin; RequiereStaff deja pasar solo a esos roles. Es
 * experiencia: quién puede ver qué lo deciden el rol y RLS en la base
 * (docs/reglas-de-acceso.md).
 */
export function LayoutAdmin() {
  const { slug } = useGym()
  const admin = useMembresia().roles.includes('admin')
  const enlaces: Enlace[] = [
    { a: rutasAdmin.panel(slug), texto: 'panel', icono: LayoutDashboard, exacto: true },
    // F6-13: pagos por revisar, solicitudes de datos y enlace de registro.
    ...(admin ? [{ a: rutasAdmin.gestion(slug), texto: 'gestion' as const, icono: ClipboardList }] : []),
    { a: rutasAdmin.clases(slug), texto: 'clases', icono: CalendarDays },
    { a: rutasAdmin.wod(slug), texto: 'wod', icono: Dumbbell },
    { a: rutasAdmin.equipamiento(slug), texto: 'equipamiento', icono: Weight },
    { a: rutasAdmin.atletas(slug), texto: 'atletas', icono: Users },
    // Pagos y Equipo solo para el admin: el coach no los lee (RLS).
    ...(admin ? [{ a: rutasAdmin.pagos(slug), texto: 'pagos' as const, icono: CreditCard }] : []),
    { a: rutasAdmin.planes(slug), texto: 'planes', icono: Tags },
    { a: rutasAdmin.muro(slug), texto: 'muro', icono: Megaphone },
    ...(admin ? [{ a: rutasAdmin.equipo(slug), texto: 'equipo' as const, icono: UserCog }] : []),
    // Su propio perfil, sin pasar a la vista de atleta.
    { a: rutasAdmin.perfil(slug), texto: 'miPerfil', icono: User },
  ]

  return (
    <div className="flex min-h-svh flex-col md:flex-row">
      <Navegacion
        enlaces={enlaces}
        className="sticky top-0 overflow-x-auto md:h-svh md:w-56 md:flex-col md:justify-start md:border-t-0 md:border-r"
      />
      <div className="flex-1">
        <EncabezadoGym cambiarVista={{ a: rutasAtleta.inicio(slug), texto: 'irAtleta', icono: Smartphone }} />
        <main className="px-5 pt-1 pb-8 md:px-8">
          <Outlet />
        </main>
      </div>
    </div>
  )
}

/**
 * Logo y nombre del gym arriba de cada pantalla, con el selector de idioma.
 * Coach y admin tienen además el botón para pasar de una vista a la otra.
 */
function EncabezadoGym({ cambiarVista }: { cambiarVista?: Enlace }) {
  const { t } = useTranslation()
  const { nombre } = useGym()

  return (
    <header className="flex items-center justify-between gap-3 px-5 pt-4 pb-2 md:px-8">
      <div className="flex min-w-0 items-center gap-2.5">
        {/* El ícono de la app. El logo de cada gym llega cuando existan los archivos en Storage. */}
        <img src="/iconos/icono-192.png" alt="" className="size-9 shrink-0 rounded-[10px]" />
        <span className="titulo truncate text-xl tracking-wide">{nombre}</span>
      </div>
      <div className="flex items-center gap-2">
        <SelectorIdioma />
        {cambiarVista && (
          <Link
            to={cambiarVista.a}
            aria-label={t(`nav.${cambiarVista.texto}`)}
            title={t(`nav.${cambiarVista.texto}`)}
            className={botonIcono}
          >
            <cambiarVista.icono className="size-5" aria-hidden />
          </Link>
        )}
        {/* Al cerrar sesión, RequiereSesion lleva a /entrar. */}
        <button
          type="button"
          aria-label={t('auth.salir')}
          title={t('auth.salir')}
          onClick={() => void supabase.auth.signOut()}
          className={botonIcono}
        >
          <LogOut className="size-5" aria-hidden />
        </button>
      </div>
    </header>
  )
}

const botonIcono =
  'flex size-11 items-center justify-center rounded-xl border bg-card text-muted-foreground hover:text-foreground'

function Navegacion({ enlaces, className }: { enlaces: Enlace[]; className?: string }) {
  const { t } = useTranslation()

  return (
    <nav className={cn('flex justify-around border-t bg-card', className)}>
      {enlaces.map(({ a, texto, icono: Icono, exacto }) => (
        <NavLink
          key={a}
          to={a}
          end={exacto}
          className={({ isActive }) =>
            cn(
              'flex min-w-16 flex-col items-center gap-1 px-2 py-2 text-xs md:flex-row md:gap-3 md:px-4 md:py-3 md:text-sm',
              isActive ? 'font-bold text-primary' : 'text-muted-foreground hover:text-foreground',
            )
          }
        >
          <Icono className="size-[22px]" aria-hidden />
          {t(`nav.${texto}`)}
        </NavLink>
      ))}
    </nav>
  )
}
