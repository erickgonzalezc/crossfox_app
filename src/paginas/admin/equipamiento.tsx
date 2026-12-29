import { Pencil, Plus, Trash2 } from 'lucide-react'
import { useEffect, useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'

import { AreaTexto, Aviso, Campo } from '@/components/formulario'
import { Button } from '@/components/ui/button'
import { supabase } from '@/lib/supabase'
import { cn } from '@/lib/utils'
import { useMembresia } from '@/sesion/contexto-membresia'
import { CATEGORIAS_EQUIPO, COLUMNAS_EQUIPO, otraUnidad, type CategoriaEquipo, type Equipo } from '@/wod/equipo'
import { UNIDADES, type Unidad } from '@/wod/wod'

/**
 * F4-09: el equipamiento del box (barras, mancuernas, discos, kettlebells...)
 * y la unidad de sus pesos, que el editor de WOD propone (F4-05). El admin lo
 * edita; el coach lo consulta para programar con lo que hay (RLS).
 */
export function Equipamiento() {
  const { t } = useTranslation()
  const { gymId, roles } = useMembresia()
  const admin = roles.includes('admin')
  const [equipos, setEquipos] = useState<Equipo[] | null>(null)
  const [error, setError] = useState(false)
  const [recargas, setRecargas] = useState(0)
  /** El id del equipo que se edita, 'nuevo' o nada. */
  const [abierto, setAbierto] = useState<string | null>(null)
  const [configuracion, setConfiguracion] = useState<Record<string, unknown> | null>(null)
  const [avisoUnidad, setAvisoUnidad] = useState<'ok' | 'error' | null>(null)

  useEffect(() => {
    let vigente = true
    supabase
      .from('gyms')
      .select('configuracion')
      .eq('id', gymId)
      .single()
      .then(({ data }) => vigente && data && setConfiguracion((data.configuracion ?? {}) as Record<string, unknown>))
    return () => {
      vigente = false
    }
  }, [gymId])

  useEffect(() => {
    let vigente = true
    supabase
      .from('equipos')
      .select(COLUMNAS_EQUIPO)
      .eq('gym_id', gymId)
      .order('categoria')
      .order('peso', { nullsFirst: true })
      .order('nombre')
      .then(({ data, error: err }) => {
        if (!vigente) return
        if (err) setError(true)
        else setEquipos(data)
      })
    return () => {
      vigente = false
    }
  }, [gymId, recargas])

  const unidadBox: Unidad = configuracion?.unidad_peso === 'lb' ? 'lb' : 'kg'

  async function cambiarUnidad(u: Unidad) {
    if (!configuracion || u === unidadBox) return
    setAvisoUnidad(null)
    const siguiente = { ...configuracion, unidad_peso: u }
    const { error: err } = await supabase.from('gyms').update({ configuracion: siguiente }).eq('id', gymId)
    if (err) return setAvisoUnidad('error')
    setConfiguracion(siguiente)
    setAvisoUnidad('ok')
  }

  const alTerminar = (cambio: boolean) => {
    setAbierto(null)
    if (cambio) setRecargas((n) => n + 1)
  }

  if (error) return <Aviso tipo="error">{t('equipamiento.errorCarga')}</Aviso>

  return (
    <section className="mx-auto flex w-full max-w-2xl flex-col gap-4">
      <div className="flex flex-col gap-1">
        <h1 className="titulo text-[34px]">{t('pantallas.equipamiento')}</h1>
        <p className="text-sm text-muted-foreground">
          {t(admin ? 'equipamiento.detalle' : 'equipamiento.detalleCoach')}
        </p>
      </div>

      {configuracion && (
        <div className="flex flex-col gap-3 rounded-2xl border bg-card p-5">
          <div className="flex flex-col gap-1">
            <h2 className="titulo text-2xl">{t('equipamiento.unidadTitulo')}</h2>
            <p className="text-sm text-muted-foreground">{t('equipamiento.unidadDetalle')}</p>
          </div>
          <Chips
            valor={unidadBox}
            alCambiar={(u) => void cambiarUnidad(u)}
            deshabilitado={!admin}
            etiqueta={t('equipamiento.unidadTitulo')}
          />
          {avisoUnidad === 'ok' && <p className="text-sm text-exito">{t('equipo.guardado')}</p>}
          {avisoUnidad === 'error' && <Aviso tipo="error">{t('equipamiento.error')}</Aviso>}
        </div>
      )}

      {admin && abierto === 'nuevo' && (
        <FormularioEquipo unidadBox={unidadBox} alTerminar={alTerminar} />
      )}
      {admin && abierto !== 'nuevo' && (
        <Button className="h-11 self-start rounded-xl font-bold" onClick={() => setAbierto('nuevo')}>
          <Plus aria-hidden />
          {t('equipamiento.agregar')}
        </Button>
      )}

      {equipos && equipos.length === 0 && (
        <p className="rounded-2xl border border-dashed p-5 text-sm text-muted-foreground">
          {t(admin ? 'equipamiento.vacio' : 'equipamiento.vacioCoach')}
        </p>
      )}

      {CATEGORIAS_EQUIPO.map((categoria) => {
        const deEsta = (equipos ?? []).filter((e) => e.categoria === categoria)
        if (deEsta.length === 0) return null
        return (
          <div key={categoria} className="flex flex-col gap-2 rounded-2xl border bg-card p-5">
            <h2 className="titulo text-xl">{t(`equipamiento.categorias.${categoria}`)}</h2>
            <ul className="flex flex-col divide-y">
              {deEsta.map((e) =>
                abierto === e.id ? (
                  <li key={e.id} className="py-3">
                    <FormularioEquipo equipo={e} unidadBox={unidadBox} alTerminar={alTerminar} />
                  </li>
                ) : (
                  <FilaEquipo key={e.id} equipo={e} admin={admin} editar={() => setAbierto(e.id)} />
                ),
              )}
            </ul>
          </div>
        )
      })}
    </section>
  )
}

function FilaEquipo({ equipo, admin, editar }: { equipo: Equipo; admin: boolean; editar: () => void }) {
  const { t, i18n } = useTranslation()
  const numero = new Intl.NumberFormat(i18n.language, { maximumFractionDigits: 1 })
  const peso = equipo.peso === null ? null : Number(equipo.peso)
  const unidad = equipo.unidad as Unidad
  const otra = peso === null ? null : otraUnidad(peso, unidad)

  return (
    <li className="flex items-start justify-between gap-3 py-2.5">
      <div className={cn('flex flex-col gap-0.5', !equipo.activo && 'text-muted-foreground')}>
        <span className="text-sm font-semibold">
          {equipo.nombre}
          {peso !== null && ` · ${numero.format(peso)} ${unidad}`}
          {!equipo.activo && ` · ${t('equipamiento.desactivado')}`}
        </span>
        <span className="text-xs text-muted-foreground">
          {t('equipamiento.cantidadDe', { count: equipo.cantidad })}
          {otra && ` · ≈ ${numero.format(otra.peso)} ${otra.unidad}`}
        </span>
        {equipo.notas && <span className="text-xs whitespace-pre-line text-muted-foreground">{equipo.notas}</span>}
      </div>
      {admin && (
        <Button variant="ghost" className="h-9 shrink-0 rounded-xl" onClick={editar}>
          <Pencil aria-hidden />
          {t('equipamiento.editar')}
        </Button>
      )}
    </li>
  )
}

/** Los chips kg / lb. */
function Chips({
  valor,
  alCambiar,
  deshabilitado,
  etiqueta,
}: {
  valor: Unidad
  alCambiar: (u: Unidad) => void
  deshabilitado?: boolean
  etiqueta: string
}) {
  const { t } = useTranslation()
  return (
    <div className="flex flex-wrap gap-2" role="group" aria-label={etiqueta}>
      {UNIDADES.map((u) => (
        <button
          key={u}
          type="button"
          aria-pressed={valor === u}
          disabled={deshabilitado}
          onClick={() => alCambiar(u)}
          className={cn(
            'h-9 rounded-full border px-3 text-sm disabled:opacity-70',
            valor === u ? 'border-primary bg-primary text-primary-foreground' : 'text-muted-foreground',
          )}
        >
          {t(`editorWod.unidades.${u}`)}
        </button>
      ))}
    </div>
  )
}

function FormularioEquipo({
  equipo,
  unidadBox,
  alTerminar,
}: {
  equipo?: Equipo
  unidadBox: Unidad
  alTerminar: (cambio: boolean) => void
}) {
  const { t } = useTranslation()
  const { gymId } = useMembresia()
  const [categoria, setCategoria] = useState<CategoriaEquipo>((equipo?.categoria as CategoriaEquipo) ?? 'barra')
  const [nombre, setNombre] = useState(equipo?.nombre ?? '')
  const [peso, setPeso] = useState(equipo?.peso === null || !equipo ? '' : String(equipo.peso))
  const [unidad, setUnidad] = useState<Unidad>((equipo?.unidad as Unidad) ?? unidadBox)
  const [cantidad, setCantidad] = useState(String(equipo?.cantidad ?? 1))
  const [notas, setNotas] = useState(equipo?.notas ?? '')
  const [ocupado, setOcupado] = useState(false)
  const [aviso, setAviso] = useState(false)
  const [confirmar, setConfirmar] = useState(false)

  async function guardar(evento: FormEvent) {
    evento.preventDefault()
    setOcupado(true)
    setAviso(false)
    const datos = {
      categoria,
      nombre: nombre.trim(),
      peso: peso === '' ? null : Number(peso),
      unidad,
      cantidad: Number(cantidad),
      notas: notas.trim(),
    }
    const { error } = equipo
      ? await supabase.from('equipos').update(datos).eq('id', equipo.id)
      : await supabase.from('equipos').insert({ ...datos, gym_id: gymId })
    setOcupado(false)
    if (error) return setAviso(true)
    alTerminar(true)
  }

  async function cambiarActivo() {
    if (!equipo) return
    setOcupado(true)
    const { error } = await supabase.from('equipos').update({ activo: !equipo.activo }).eq('id', equipo.id)
    setOcupado(false)
    if (error) return setAviso(true)
    alTerminar(true)
  }

  async function borrar() {
    if (!equipo) return
    setOcupado(true)
    const { error } = await supabase.from('equipos').delete().eq('id', equipo.id)
    setOcupado(false)
    if (error) return setAviso(true)
    alTerminar(true)
  }

  return (
    <form onSubmit={guardar} className="flex flex-col gap-3 rounded-2xl border bg-card p-5">
      <h3 className="titulo text-xl">{t(equipo ? 'equipamiento.editarTitulo' : 'equipamiento.nuevoTitulo')}</h3>

      <label className="flex flex-col gap-1.5 text-sm font-semibold">
        {t('equipamiento.categoria')}
        <select
          value={categoria}
          onChange={(e) => setCategoria(e.target.value as CategoriaEquipo)}
          className="h-11 rounded-[10px] border bg-background px-3 text-[15px] font-normal"
        >
          {CATEGORIAS_EQUIPO.map((c) => (
            <option key={c} value={c}>
              {t(`equipamiento.categorias.${c}`)}
            </option>
          ))}
        </select>
      </label>

      <Campo
        etiqueta={t('equipamiento.nombre')}
        placeholder={t(`equipamiento.ejemplos.${categoria}`)}
        required
        maxLength={80}
        value={nombre}
        onChange={(e) => setNombre(e.target.value)}
      />

      <div className="grid grid-cols-2 gap-3">
        <Campo
          etiqueta={t('equipamiento.peso')}
          ayuda={t('equipamiento.pesoAyuda')}
          type="number"
          inputMode="decimal"
          min={0.25}
          max={1000}
          step={0.25}
          value={peso}
          onChange={(e) => setPeso(e.target.value)}
        />
        <Campo
          etiqueta={t('equipamiento.cantidad')}
          type="number"
          inputMode="numeric"
          min={0}
          max={999}
          required
          value={cantidad}
          onChange={(e) => setCantidad(e.target.value)}
        />
      </div>

      <fieldset className="flex flex-col gap-1.5">
        <legend className="mb-1.5 text-sm font-semibold">{t('equipamiento.unidad')}</legend>
        <Chips valor={unidad} alCambiar={setUnidad} etiqueta={t('equipamiento.unidad')} />
      </fieldset>

      <AreaTexto
        etiqueta={t('equipamiento.notas')}
        placeholder={t('equipamiento.notasEjemplo')}
        maxLength={500}
        value={notas}
        onChange={(e) => setNotas(e.target.value)}
      />

      {aviso && <Aviso tipo="error">{t('equipamiento.error')}</Aviso>}

      <div className="flex flex-wrap gap-2">
        <Button type="submit" className="h-11 rounded-xl font-bold" disabled={ocupado}>
          {t('equipamiento.guardar')}
        </Button>
        <Button type="button" variant="outline" className="h-11 rounded-xl" onClick={() => alTerminar(false)}>
          {t('equipamiento.cancelar')}
        </Button>
        {equipo && (
          <>
            <Button type="button" variant="ghost" className="h-11 rounded-xl" disabled={ocupado} onClick={cambiarActivo}>
              {t(equipo.activo ? 'equipamiento.desactivar' : 'equipamiento.reactivar')}
            </Button>
            <Button
              type="button"
              variant="ghost"
              className="h-11 rounded-xl text-destructive"
              onClick={() => setConfirmar(true)}
            >
              <Trash2 aria-hidden />
              {t('equipamiento.borrar')}
            </Button>
          </>
        )}
      </div>

      {equipo && confirmar && (
        <div className="flex flex-wrap items-center gap-2 rounded-xl border border-destructive/40 p-3">
          <span className="flex-1 text-sm">{t('equipamiento.confirmarBorrar', { nombre: equipo.nombre })}</span>
          <Button type="button" variant="outline" className="h-9 rounded-lg" onClick={() => setConfirmar(false)}>
            {t('equipamiento.cancelar')}
          </Button>
          <Button type="button" variant="destructive" className="h-9 rounded-lg" disabled={ocupado} onClick={borrar}>
            {t('equipamiento.borrar')}
          </Button>
        </div>
      )}
    </form>
  )
}
