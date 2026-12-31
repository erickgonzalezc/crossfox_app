import { ChevronLeft } from 'lucide-react'
import { useEffect, useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Link, useNavigate, useSearchParams } from 'react-router'

import { Aviso } from '@/components/formulario'
import { fechaHoy, sumarDias } from '@/i18n/formato'
import { supabase } from '@/lib/supabase'
import { useGym } from '@/rutas/contexto-gym'
import { rutasAdmin } from '@/rutas/rutas'
import { useMembresia } from '@/sesion/contexto-membresia'
import { COLUMNAS_WOD, type Unidad, type Wod } from '@/wod/wod'

import { FormularioWod, type AtletaPrograma, type CicloRango, type Tipo } from './formulario-wod'

const FECHA = /^\d{4}-\d{2}-\d{2}$/

const nombreCompleto = (m: { nombre: string; apellidos: string }) => [m.nombre, m.apellidos].filter(Boolean).join(' ')

/** Lo que necesita el formulario, ya cargado. */
type Datos = {
  tipos: Tipo[]
  unidadBox: Unidad
  usados: Set<string | null>
  atletasLibres: AtletaPrograma[]
  ciclo: CicloRango | null
  /** El WOD que se edita o del que se copia, con su atleta si es personal. */
  wod: Wod | null
  atleta: AtletaPrograma | null
  /** Un WOD de la biblioteca: sin fecha ni tipo de clase. */
  biblioteca: boolean
}

/**
 * /{gym}/admin/wod/edit: el formulario del WOD en su propia página, en lugar
 * de abrirse dentro del editor (F4-02, F4-05, F4-10).
 *
 *   ?date=          el día (un WOD nuevo; si falta, hoy)
 *   ?id=            editar ese WOD
 *   ?copy=          duplicar ese WOD (F4-05); la copia va al día siguiente
 *   ?athlete=       un WOD nuevo para el programa personal de ese atleta
 *   ?cycle=         programando un ciclo (F4-07)
 *   ?library=1      un WOD nuevo de la biblioteca (F4-07); con ?id= de uno
 *                   sin fecha, también es de la biblioteca
 *
 * Guardar o cancelar vuelve al editor en el día del WOD; si es un programa
 * personal, a la pestaña Programas con ese atleta abierto; si es de la
 * biblioteca, a la biblioteca.
 */
export function EscribirWod() {
  const { t } = useTranslation()
  const { gymId, roles } = useMembresia()
  const { slug } = useGym()
  const navigate = useNavigate()
  const [parametros] = useSearchParams()
  const [hoy] = useState(fechaHoy)
  const id = parametros.get('id')
  const copiaDe = parametros.get('copy')
  const atletaPedido = parametros.get('athlete')
  const cicloId = parametros.get('cycle')
  const nuevoEnBiblioteca = parametros.get('library') === '1'
  const pedida = parametros.get('date')
  const diaPedido = pedida && FECHA.test(pedida) ? pedida : hoy
  const [datos, setDatos] = useState<(Datos & { fecha: string }) | null>(null)
  const [error, setError] = useState(false)

  useEffect(() => {
    let vigente = true
    const cargar = async () => {
      // Primero el WOD que se edita o se copia: de él sale la fecha.
      const fuenteId = id ?? copiaDe
      let wod: (Wod & { atleta: { nombre: string; apellidos: string } | null }) | null = null
      if (fuenteId) {
        const { data, error: e } = await supabase
          .from('wods')
          .select(`${COLUMNAS_WOD}, atleta:miembros!wods_gym_id_miembro_id_fkey(nombre, apellidos)`)
          .eq('id', fuenteId)
          .maybeSingle()
        if (e || !data) throw e ?? new Error('sin WOD')
        wod = data
      }

      // F4-07: la biblioteca no tiene día: solo hace falta la unidad del box.
      if ((nuevoEnBiblioteca && !fuenteId) || (id && wod && wod.fecha === null)) {
        const gym = await supabase.from('gyms').select('configuracion').eq('id', gymId).single()
        const config = (gym.data?.configuracion ?? {}) as Record<string, unknown>
        return {
          fecha: '',
          tipos: [],
          unidadBox: (config.unidad_peso === 'lb' ? 'lb' : 'kg') as Unidad,
          usados: new Set<string | null>(),
          atletasLibres: [],
          ciclo: null,
          wod,
          atleta: null,
          biblioteca: true,
        }
      }
      const fecha = id && wod?.fecha ? wod.fecha : copiaDe ? sumarDias(diaPedido > hoy ? diaPedido : hoy, 1) : diaPedido

      const [tc, gym, delDia, conPrograma, ciclo] = await Promise.all([
        supabase.from('tipos_clase').select('id, nombre, color, activo').eq('gym_id', gymId).order('nombre'),
        supabase.from('gyms').select('configuracion').eq('id', gymId).single(),
        supabase.from('wods').select('tipo_clase_id, miembro_id').eq('gym_id', gymId).eq('fecha', fecha),
        supabase.rpc('atletas_con_programa', { p_gym_id: gymId, p_fecha: fecha }),
        cicloId
          ? supabase.from('ciclos_programacion').select('id, nombre, inicio, semanas').eq('id', cicloId).maybeSingle()
          : Promise.resolve({ data: null, error: null }),
      ])
      if (tc.error || delDia.error) throw tc.error ?? delDia.error

      const config = (gym.data?.configuracion ?? {}) as Record<string, unknown>
      const conWod = new Set((delDia.data ?? []).map((w) => w.miembro_id).filter(Boolean))
      const atletasLibres = (conPrograma.data ?? [])
        .filter((a) => !conWod.has(a.miembro_id))
        .map((a) => ({ id: a.miembro_id, nombre: nombreCompleto(a) }))
        .sort((a, b) => a.nombre.localeCompare(b.nombre))
      const atleta = wod?.miembro_id
        ? { id: wod.miembro_id, nombre: wod.atleta ? nombreCompleto(wod.atleta) : '—' }
        : (atletasLibres.find((a) => a.id === atletaPedido) ?? null)
      const c = ciclo.data
      return {
        fecha,
        tipos: tc.data,
        unidadBox: (config.unidad_peso === 'lb' ? 'lb' : 'kg') as Unidad,
        usados: new Set((delDia.data ?? []).filter((w) => !w.miembro_id).map((w) => w.tipo_clase_id)),
        atletasLibres,
        ciclo: c ? { id: c.id, nombre: c.nombre, inicio: c.inicio, fin: sumarDias(c.inicio, c.semanas * 7 - 1) } : null,
        wod,
        atleta,
        biblioteca: false,
      }
    }
    cargar()
      .then((d) => vigente && setDatos(d))
      .catch(() => vigente && setError(true))
    return () => {
      vigente = false
    }
  }, [gymId, id, copiaDe, atletaPedido, cicloId, diaPedido, hoy, nuevoEnBiblioteca])

  /**
   * De vuelta al editor, en el día del WOD. Con un programa personal, a la
   * pestaña Programas: con el atleta abierto, o en la lista (atleta = '').
   */
  const volver = (fecha: string, atleta: string | null) => {
    const base = rutasAdmin.wodEnFecha(slug, fecha, cicloId ?? undefined)
    if (atleta === null) return navigate(base)
    navigate(`${base}&view=programs${atleta ? `&athlete=${atleta}` : ''}`)
  }
  const fechaVuelta = datos?.wod?.fecha && id ? datos.wod.fecha : diaPedido
  /** Cancelar: a donde estaba. */
  const cancelar = () => {
    if (datos?.biblioteca) return navigate(rutasAdmin.biblioteca(slug))
    if (datos?.wod?.miembro_id) return volver(fechaVuelta, datos.wod.miembro_id)
    volver(fechaVuelta, atletaPedido ? '' : null)
  }

  return (
    <section className="mx-auto flex w-full max-w-2xl flex-col gap-4">
      <Link
        to={
          datos?.biblioteca || (nuevoEnBiblioteca && !id)
            ? rutasAdmin.biblioteca(slug)
            : rutasAdmin.wodEnFecha(slug, fechaVuelta, cicloId ?? undefined)
        }
        className="flex items-center gap-1 self-start text-sm font-semibold text-muted-foreground hover:text-foreground"
      >
        <ChevronLeft className="size-4" aria-hidden />
        {t(datos?.biblioteca || (nuevoEnBiblioteca && !id) ? 'pantallas.biblioteca' : 'pantallas.editorWod')}
      </Link>
      {error ? (
        <Aviso tipo="error">{t('editorWod.errorCarga')}</Aviso>
      ) : !datos ? (
        <div className="h-96" aria-busy="true" />
      ) : (
        <FormularioWod
          biblioteca={datos.biblioteca}
          wod={id ? (datos.wod ?? undefined) : undefined}
          base={copiaDe ? (datos.wod ?? undefined) : undefined}
          fecha={datos.fecha}
          tipos={datos.tipos}
          usados={datos.usados}
          admin={roles.includes('admin')}
          unidadBox={datos.unidadBox}
          ciclo={datos.ciclo}
          atleta={datos.atleta}
          atletasLibres={id || copiaDe ? [] : datos.atletasLibres}
          alTerminar={(cambio, fecha, atleta) => {
            if (!cambio) return cancelar()
            if (datos.biblioteca) return navigate(rutasAdmin.biblioteca(slug))
            // Borrado (sin fecha): al día que se veía; un programa, a la lista.
            if (!fecha) return volver(fechaVuelta, datos.wod?.miembro_id ? '' : null)
            volver(fecha, atleta ?? null)
          }}
        />
      )}
    </section>
  )
}
