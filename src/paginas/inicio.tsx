import { CalendarDays, Check, ChevronRight, Clock } from 'lucide-react'
import { useEffect, useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'

import { Aviso } from '@/components/formulario'
import { TarjetaConstancia } from '@/constancia/tarjeta-constancia'
import { buttonVariants } from '@/components/ui/button'
import type es from '@/i18n/textos/es.json'
import { supabase } from '@/lib/supabase'
import { cn } from '@/lib/utils'
import { useMiPlan } from '@/pagos/mi-plan'
import { TarjetaMiPlan } from '@/pagos/tarjeta-mi-plan'
import { AnunciosDelGym } from '@/paginas/anuncios'
import { useGym } from '@/rutas/contexto-gym'
import { rutasAtleta } from '@/rutas/rutas'
import { useMembresia } from '@/sesion/contexto-membresia'
import { esStaff } from '@/sesion/membresia'

/** Lo que completar_perfil() puede decir que falta, en el orden en que se pide. */
type Requisito = 'nombre' | 'descargo' | 'ficha_salud' | 'contacto_emergencia'
type Texto = keyof typeof es.bienvenida.requisitos

const REQUISITOS: { requisito: Requisito; texto: Texto; a: (gym: string) => string }[] = [
  { requisito: 'nombre', texto: 'nombre', a: rutasAtleta.perfil },
  { requisito: 'descargo', texto: 'descargo', a: rutasAtleta.consentimientos },
  { requisito: 'ficha_salud', texto: 'fichaSalud', a: rutasAtleta.salud },
  { requisito: 'contacto_emergencia', texto: 'contacto', a: rutasAtleta.contactos },
]

type Carga = { estado: 'cargando' } | { estado: 'listo'; nombre: string; faltan: string[] } | { estado: 'error' }

/**
 * /{gym}: inicio del atleta. Mientras el perfil no esté completo es la
 * bienvenida (F1-14): muestra lo que falta y no deja reservar. También muestra
 * el plan y lleva a reportar el pago (F2-05). El resto del inicio (próxima
 * clase, WOD del día) llega con las fases 3 y 4.
 */
export function Inicio() {
  const { t } = useTranslation()
  const gym = useGym()
  const membresia = useMembresia()
  const [carga, setCarga] = useState<Carga>({ estado: 'cargando' })
  const miPlan = useMiPlan()

  useEffect(() => {
    let vigente = true
    // completar_perfil() revisa los requisitos en la base y marca el perfil
    // como completo cuando ya no falta nada.
    Promise.all([
      supabase.rpc('completar_perfil', { p_gym_id: membresia.gymId }),
      supabase.from('miembros').select('nombre').eq('id', membresia.id).single(),
    ]).then(([faltan, miembro]) => {
      if (!vigente) return
      if (faltan.error || miembro.error) setCarga({ estado: 'error' })
      else setCarga({ estado: 'listo', nombre: miembro.data.nombre, faltan: faltan.data })
    })
    return () => {
      vigente = false
    }
  }, [membresia.gymId, membresia.id])

  if (carga.estado === 'cargando') return <div className="h-96" aria-busy="true" />
  if (carga.estado === 'error') return <Aviso tipo="error">{t('bienvenida.errorCargar')}</Aviso>

  const completo = carga.faltan.length === 0
  const hechos = REQUISITOS.length - REQUISITOS.filter((r) => carga.faltan.includes(r.requisito)).length
  const pendiente = membresia.estado === 'pendiente'
  const conPlan = miPlan.plan?.actual != null
  const congelada = miPlan.plan?.situacion === 'congelada'
  // El staff (coach o admin) entrena sin plan; igual necesita el perfil completo.
  const staff = esStaff(membresia)
  const puedeReservar = completo && !pendiente && (staff || (conPlan && !congelada))
  const porQueNo = !completo
    ? 'bienvenida.reservarIncompleto'
    : pendiente
      ? 'bienvenida.reservarPendiente'
      : congelada && !staff
        ? 'bienvenida.reservarCongelada'
        : 'bienvenida.reservarSinPlan'

  return (
    <section className="mx-auto flex w-full max-w-md flex-col gap-5">
      <h1 className="titulo text-[34px]">
        {carga.nombre ? t('bienvenida.hola', { nombre: carga.nombre }) : t('bienvenida.holaSinNombre')}
      </h1>

      <AnunciosDelGym />

      {completo && (
        <div role="status" className="flex items-center gap-4 rounded-2xl border border-exito bg-card p-5">
          <span className="flex size-12 shrink-0 items-center justify-center rounded-full bg-exito text-background">
            <Check className="size-7" aria-hidden />
          </span>
          <div className="flex flex-col gap-0.5">
            <span className="titulo text-2xl">{t('bienvenida.completoTitulo')}</span>
            <span className="text-sm text-muted-foreground">
              {t(pendiente ? 'bienvenida.completoPendiente' : 'bienvenida.completo')}
            </span>
          </div>
        </div>
      )}

      {pendiente && (
        <p className="flex gap-2 rounded-2xl border border-alerta p-4 text-sm">
          <Clock className="mt-0.5 size-4 shrink-0 text-alerta" aria-hidden />
          {t(completo ? 'bienvenida.cuentaPendienteCompleto' : 'bienvenida.cuentaPendiente', { gym: gym.nombre })}
        </p>
      )}

      {miPlan.plan && <TarjetaMiPlan plan={miPlan.plan} />}

      {/* F7-10: la racha y la meta del mes, para quien entrena (también el staff que es atleta). */}
      {!pendiente && membresia.roles.includes('atleta') && <TarjetaConstancia />}

      {!completo && (
        <div className="flex flex-col gap-3 rounded-2xl border bg-card p-5">
          <div className="flex items-baseline justify-between gap-3">
            <h2 className="titulo text-2xl">{t('bienvenida.completaTitulo')}</h2>
            <span className="text-sm text-muted-foreground">
              {t('bienvenida.progreso', { hechos, total: REQUISITOS.length })}
            </span>
          </div>
          <p className="text-sm text-muted-foreground">{t('bienvenida.completaDetalle')}</p>
          <ol className="flex flex-col gap-2">
            {REQUISITOS.map(({ requisito, texto, a }) => {
              const listo = !carga.faltan.includes(requisito)
              return (
                <li key={requisito}>
                  <Link
                    to={a(gym.slug)}
                    className="flex items-center gap-3 rounded-xl border bg-background p-3 hover:bg-elevada"
                  >
                    <span
                      className={cn(
                        'flex size-7 shrink-0 items-center justify-center rounded-full border-2',
                        listo ? 'border-exito bg-exito text-background' : 'border-border',
                      )}
                    >
                      {listo && <Check className="size-4" aria-hidden />}
                    </span>
                    <span className={cn('flex-1 text-sm font-semibold', listo && 'text-muted-foreground line-through')}>
                      {t(`bienvenida.requisitos.${texto}`)}
                      <span className="sr-only"> · {t(listo ? 'bienvenida.hecho' : 'bienvenida.falta')}</span>
                    </span>
                    <ChevronRight className="size-5 text-muted-foreground" aria-hidden />
                  </Link>
                </li>
              )
            })}
          </ol>
        </div>
      )}

      {/* Reservar exige el perfil completo, la cuenta activa y una membresía vigente.
          El staff no necesita membresía. reservar_clase() lo vuelve a revisar en la base. */}
      {puedeReservar ? (
        <Link
          to={rutasAtleta.reservas(gym.slug)}
          className={buttonVariants({ className: 'h-13 w-full rounded-[14px] text-[15px] font-bold' })}
        >
          <CalendarDays aria-hidden />
          {t('bienvenida.reservar')}
        </Link>
      ) : (
        <div className="flex flex-col gap-2">
          <button
            type="button"
            disabled
            aria-describedby="por-que-no-reservar"
            className={buttonVariants({ className: 'h-13 w-full rounded-[14px] text-[15px] font-bold' })}
          >
            <CalendarDays aria-hidden />
            {t('bienvenida.reservar')}
          </button>
          <p id="por-que-no-reservar" className="text-center text-sm text-muted-foreground">
            {t(porQueNo)}
          </p>
        </div>
      )}
    </section>
  )
}
