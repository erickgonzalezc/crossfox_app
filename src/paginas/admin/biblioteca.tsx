import { CalendarPlus, ChevronLeft, Pencil, Plus } from 'lucide-react'
import { useEffect, useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Link, useNavigate } from 'react-router'

import { Aviso, Campo } from '@/components/formulario'
import { Button } from '@/components/ui/button'
import { fechaHoy, sumarDias } from '@/i18n/formato'
import { supabase } from '@/lib/supabase'
import { useGym } from '@/rutas/contexto-gym'
import { rutasAdmin } from '@/rutas/rutas'
import { useMembresia } from '@/sesion/contexto-membresia'
import { useUnidadBox } from '@/wod/unidad-box'
import { VistaWod } from '@/wod/vista-wod'
import { COLUMNAS_WOD, type Wod } from '@/wod/wod'

import { FormularioWod } from './formulario-wod'

/**
 * F4-07: la biblioteca de WOD del gym. Son WOD sin fecha, que el atleta no ve
 * (la política de wods), para usar en cualquier día con copiar_wod(): los
 * benchmarks, los favoritos del coach o los que se repiten en cada ciclo.
 */
export function Biblioteca() {
  const { t } = useTranslation()
  const { gymId, roles } = useMembresia()
  const admin = roles.includes('admin')
  const { slug } = useGym()
  const unidadBox = useUnidadBox(gymId)
  const [wods, setWods] = useState<Wod[] | null>(null)
  const [error, setError] = useState(false)
  const [recargas, setRecargas] = useState(0)
  /** El id del WOD que se edita, el que se usa en una fecha ('usar:<id>'), 'nuevo' o nada. */
  const [abierto, setAbierto] = useState<string | null>(null)

  useEffect(() => {
    let vigente = true
    supabase
      .from('wods')
      .select(COLUMNAS_WOD)
      .eq('gym_id', gymId)
      .is('fecha', null)
      .order('titulo')
      .then(({ data, error: err }) => {
        if (!vigente) return
        if (err) setError(true)
        else setWods(data)
      })
    return () => {
      vigente = false
    }
  }, [gymId, recargas])

  const alTerminar = (cambio: boolean) => {
    setAbierto(null)
    if (cambio) setRecargas((n) => n + 1)
  }

  if (error) return <Aviso tipo="error">{t('biblioteca.errorCarga')}</Aviso>

  return (
    <section className="mx-auto flex w-full max-w-2xl flex-col gap-4">
      <Link
        to={rutasAdmin.wod(slug)}
        className="flex items-center gap-1 self-start text-sm text-muted-foreground hover:text-foreground"
      >
        <ChevronLeft aria-hidden className="size-4" />
        {t('movimientos.volver')}
      </Link>
      <div className="flex flex-col gap-1">
        <h1 className="titulo text-[34px]">{t('pantallas.biblioteca')}</h1>
        <p className="text-sm text-muted-foreground">{t('biblioteca.detalle')}</p>
      </div>

      {abierto === 'nuevo' ? (
        <FormularioWod
          biblioteca
          fecha=""
          tipos={[]}
          usados={new Set()}
          admin={admin}
          unidadBox={unidadBox}
          alTerminar={alTerminar}
        />
      ) : (
        <Button className="h-11 self-start rounded-xl font-bold" onClick={() => setAbierto('nuevo')}>
          <Plus aria-hidden />
          {t('biblioteca.nuevo')}
        </Button>
      )}

      {wods && wods.length === 0 && (
        <p className="rounded-2xl border border-dashed p-5 text-sm text-muted-foreground">{t('biblioteca.vacia')}</p>
      )}

      <ul className="flex flex-col gap-3">
        {(wods ?? []).map((w) =>
          abierto === w.id ? (
            <li key={w.id}>
              <FormularioWod
                biblioteca
                wod={w}
                fecha=""
                tipos={[]}
                usados={new Set()}
                admin={admin}
                unidadBox={unidadBox}
                alTerminar={alTerminar}
              />
            </li>
          ) : (
            <li key={w.id} className="flex flex-col gap-3 rounded-2xl border bg-card p-4">
              <VistaWod wod={w} paraQuien={t('editorWod.deBiblioteca')} />
              {abierto === `usar:${w.id}` ? (
                <UsarEnFecha wod={w} cancelar={() => setAbierto(null)} />
              ) : (
                <div className="flex flex-wrap gap-2">
                  <Button className="h-10 rounded-xl" onClick={() => setAbierto(`usar:${w.id}`)}>
                    <CalendarPlus aria-hidden />
                    {t('biblioteca.usar')}
                  </Button>
                  <Button variant="outline" className="h-10 rounded-xl" onClick={() => setAbierto(w.id)}>
                    <Pencil aria-hidden />
                    {t('editorWod.editar')}
                  </Button>
                </div>
              )}
            </li>
          ),
        )}
      </ul>
    </section>
  )
}

/** Copia un WOD de la biblioteca a una fecha y abre el editor en ese día. */
function UsarEnFecha({ wod, cancelar }: { wod: Wod; cancelar: () => void }) {
  const { t } = useTranslation()
  const { slug } = useGym()
  const navegar = useNavigate()
  const [fecha, setFecha] = useState(() => sumarDias(fechaHoy(), 1))
  const [ocupado, setOcupado] = useState(false)
  const [aviso, setAviso] = useState<'repetido' | 'error' | null>(null)

  const usar = async () => {
    setOcupado(true)
    setAviso(null)
    const { error } = await supabase.rpc('copiar_wod', { p_wod_id: wod.id, p_fecha: fecha })
    setOcupado(false)
    if (error) return setAviso(error.code === '23505' ? 'repetido' : 'error')
    navegar(rutasAdmin.wodEnFecha(slug, fecha))
  }

  return (
    <div className="flex flex-col gap-2 rounded-xl bg-muted/40 p-3">
      <div className="flex flex-wrap items-end gap-2">
        <div className="flex-1">
          <Campo
            etiqueta={t('biblioteca.queDia')}
            type="date"
            required
            value={fecha}
            onChange={(e) => setFecha(e.target.value)}
          />
        </div>
        <Button className="h-11 rounded-xl font-bold" disabled={ocupado || !fecha} onClick={() => void usar()}>
          {t('biblioteca.copiar')}
        </Button>
        <Button variant="outline" className="h-11 rounded-xl" onClick={cancelar}>
          {t('editorWod.cancelar')}
        </Button>
      </div>
      <p className="text-xs text-muted-foreground">{t('biblioteca.usarAyuda')}</p>
      {aviso === 'repetido' && <Aviso tipo="error">{t('biblioteca.repetido')}</Aviso>}
      {aviso === 'error' && <Aviso tipo="error">{t('editorWod.error')}</Aviso>}
    </div>
  )
}
