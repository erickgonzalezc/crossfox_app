import {
  CalendarDays,
  CreditCard,
  Dumbbell,
  House,
  LayoutDashboard,
  Megaphone,
  Tags,
  User,
  Users,
  type LucideIcon,
} from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { NavLink, Outlet } from 'react-router'

import { SelectorIdioma } from '@/i18n/selector-idioma'
import type es from '@/i18n/textos/es.json'
import { cn } from '@/lib/utils'
import { useGym } from './contexto-gym'
import { rutasAdmin, rutasAtleta } from './rutas'

type Enlace = { a: string; texto: keyof typeof es.nav; icono: LucideIcon; exacto?: boolean }

/** Sección del atleta: contenido arriba y navegación fija abajo, pensada para el celular. */
export function LayoutAtleta() {
  const { slug } = useGym()
  const enlaces: Enlace[] = [
    { a: rutasAtleta.inicio(slug), texto: 'inicio', icono: House, exacto: true },
    { a: rutasAtleta.reservas(slug), texto: 'reservas', icono: CalendarDays },
    { a: rutasAtleta.wod(slug), texto: 'wod', icono: Dumbbell },
    { a: rutasAtleta.muro(slug), texto: 'muro', icono: Megaphone },
    { a: rutasAtleta.perfil(slug), texto: 'perfil', icono: User },
  ]

  return (
    <div className="flex min-h-svh flex-col">
      <main className="flex-1 p-4 pb-24">
        <SelectorIdioma className="mb-2 justify-end" />
        <Outlet />
      </main>
      <Navegacion enlaces={enlaces} className="fixed inset-x-0 bottom-0" />
    </div>
  )
}

/**
 * Sección de coach y admin. Solo cambia la experiencia: quién puede ver qué
 * lo deciden el rol y RLS en la base (docs/reglas-de-acceso.md). El bloqueo
 * por rol en la pantalla llega en F1-15.
 */
export function LayoutAdmin() {
  const { slug } = useGym()
  const enlaces: Enlace[] = [
    { a: rutasAdmin.panel(slug), texto: 'panel', icono: LayoutDashboard, exacto: true },
    { a: rutasAdmin.clases(slug), texto: 'clases', icono: CalendarDays },
    { a: rutasAdmin.wod(slug), texto: 'wod', icono: Dumbbell },
    { a: rutasAdmin.atletas(slug), texto: 'atletas', icono: Users },
    { a: rutasAdmin.pagos(slug), texto: 'pagos', icono: CreditCard },
    { a: rutasAdmin.planes(slug), texto: 'planes', icono: Tags },
    { a: rutasAdmin.muro(slug), texto: 'muro', icono: Megaphone },
  ]

  return (
    <div className="flex min-h-svh flex-col md:flex-row">
      <Navegacion
        enlaces={enlaces}
        className="sticky top-0 overflow-x-auto md:h-svh md:w-56 md:flex-col md:justify-start md:border-t-0 md:border-r"
      />
      <main className="flex-1 p-4 md:p-8">
        <SelectorIdioma className="mb-2 justify-end" />
        <Outlet />
      </main>
    </div>
  )
}

function Navegacion({ enlaces, className }: { enlaces: Enlace[]; className?: string }) {
  const { t } = useTranslation()

  return (
    <nav className={cn('flex justify-around border-t bg-background', className)}>
      {enlaces.map(({ a, texto, icono: Icono, exacto }) => (
        <NavLink
          key={a}
          to={a}
          end={exacto}
          className={({ isActive }) =>
            cn(
              'flex min-w-16 flex-col items-center gap-1 px-2 py-2 text-xs md:flex-row md:gap-3 md:px-4 md:py-3 md:text-sm',
              isActive ? 'font-semibold text-foreground' : 'text-muted-foreground',
            )
          }
        >
          <Icono className="size-5" aria-hidden />
          {t(`nav.${texto}`)}
        </NavLink>
      ))}
    </nav>
  )
}
