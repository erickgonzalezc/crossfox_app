import { ChevronLeft, Pencil, Plus, Trash2 } from 'lucide-react'
import { useEffect, useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'

import { Aviso, Campo } from '@/components/formulario'
import { Button } from '@/components/ui/button'
import { supabase } from '@/lib/supabase'
import { cn } from '@/lib/utils'
import { useGym } from '@/rutas/contexto-gym'
import { rutasAdmin } from '@/rutas/rutas'
import { useMembresia } from '@/sesion/contexto-membresia'
import {
  CATEGORIAS_MOVIMIENTO,
  COLUMNAS_MOVIMIENTO,
  MEDIDAS,
  type CategoriaMovimiento,
  type Medida,
  type Movimiento,
} from '@/wod/wod'

const normalizar = (texto: string) =>
  texto
    .normalize('NFD')
    .replace(/\p{Diacritic}/gu, '')
    .trim()
    .toLowerCase()

/**
 * F4-06: el catálogo de movimientos del gym. Empieza con uno inicial que el
 * staff amplía; lo que ya no se usa se desactiva. Solo el admin borra, y solo
 * lo que ningún WOD usa (la base lo impide).
 */
export function Movimientos() {
  const { t } = useTranslation()
  const { slug } = useGym()
  const { gymId, roles } = useMembresia()
  const admin = roles.includes('admin')
  const [movimientos, setMovimientos] = useState<Movimiento[] | null>(null)
  const [error, setError] = useState(false)
  const [recargas, setRecargas] = useState(0)
  const [busqueda, setBusqueda] = useState('')
  /** El id del movimiento que se edita, 'nuevo' o nada. */
  const [abierto, setAbierto] = useState<string | null>(null)

  useEffect(() => {
    let vigente = true
    supabase
      .from('movimientos')
      .select(COLUMNAS_MOVIMIENTO)
      .eq('gym_id', gymId)
      .order('nombre')
      .then(({ data, error: err }) => {
        if (!vigente) return
        if (err) setError(true)
        else setMovimientos(data)
      })
    return () => {
      vigente = false
    }
  }, [gymId, recargas])

  const alTerminar = (cambio: boolean) => {
    setAbierto(null)
    if (cambio) setRecargas((n) => n + 1)
  }

  if (error) return <Aviso tipo="error">{t('movimientos.errorCarga')}</Aviso>

  const filtro = normalizar(busqueda)
  const visibles = (movimientos ?? []).filter((m) => normalizar(m.nombre).includes(filtro))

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
        <h1 className="titulo text-[34px]">{t('pantallas.movimientos')}</h1>
        <p className="text-sm text-muted-foreground">{t('movimientos.detalle')}</p>
      </div>

      {abierto === 'nuevo' ? (
        <FormularioMovimiento alTerminar={alTerminar} admin={admin} />
      ) : (
        <Button className="h-11 self-start rounded-xl font-bold" onClick={() => setAbierto('nuevo')}>
          <Plus aria-hidden />
          {t('movimientos.agregar')}
        </Button>
      )}

      <Campo
        etiqueta={t('movimientos.buscar')}
        type="search"
        placeholder={t('movimientos.buscarEjemplo')}
        value={busqueda}
        onChange={(e) => setBusqueda(e.target.value)}
      />

      {movimientos && visibles.length === 0 && (
        <p className="rounded-2xl border border-dashed p-5 text-sm text-muted-foreground">{t('movimientos.sinResultados')}</p>
      )}

      {CATEGORIAS_MOVIMIENTO.map((categoria) => {
        const deEsta = visibles.filter((m) => m.categoria === categoria)
        if (deEsta.length === 0) return null
        return (
          <div key={categoria} className="flex flex-col gap-2 rounded-2xl border bg-card p-5">
            <h2 className="titulo text-xl">
              {t(`movimientos.categorias.${categoria}`)} <span className="text-muted-foreground">({deEsta.length})</span>
            </h2>
            <ul className="flex flex-col divide-y">
              {deEsta.map((m) =>
                abierto === m.id ? (
                  <li key={m.id} className="py-3">
                    <FormularioMovimiento movimiento={m} admin={admin} alTerminar={alTerminar} />
                  </li>
                ) : (
                  <li key={m.id} className="flex items-center justify-between gap-3 py-2">
                    <span className={cn('text-sm', !m.activo && 'text-muted-foreground')}>
                      <span className="font-semibold">{m.nombre}</span>
                      <span className="text-muted-foreground"> · {t(`movimientos.medidas.${m.medida as Medida}`)}</span>
                      {!m.activo && ` · ${t('movimientos.desactivado')}`}
                    </span>
                    <Button
                      variant="ghost"
                      className="h-9 shrink-0 rounded-xl"
                      aria-label={t('movimientos.editarNombre', { nombre: m.nombre })}
                      onClick={() => setAbierto(m.id)}
                    >
                      <Pencil aria-hidden />
                      {t('movimientos.editar')}
                    </Button>
                  </li>
                ),
              )}
            </ul>
          </div>
        )
      })}
    </section>
  )
}

function FormularioMovimiento({
  movimiento,
  admin,
  alTerminar,
}: {
  movimiento?: Movimiento
  admin: boolean
  alTerminar: (cambio: boolean) => void
}) {
  const { t } = useTranslation()
  const { gymId } = useMembresia()
  const [nombre, setNombre] = useState(movimiento?.nombre ?? '')
  const [categoria, setCategoria] = useState<CategoriaMovimiento>(
    (movimiento?.categoria as CategoriaMovimiento) ?? 'halterofilia',
  )
  const [medida, setMedida] = useState<Medida>((movimiento?.medida as Medida) ?? 'peso')
  const [ocupado, setOcupado] = useState(false)
  const [aviso, setAviso] = useState<'repetido' | 'enUso' | 'error' | null>(null)
  const [confirmar, setConfirmar] = useState(false)

  const fallo = (codigo?: string) => {
    setOcupado(false)
    setAviso(codigo === '23505' ? 'repetido' : codigo === '23503' ? 'enUso' : 'error')
  }

  async function guardar(evento: FormEvent) {
    evento.preventDefault()
    setOcupado(true)
    setAviso(null)
    const datos = { nombre: nombre.trim(), categoria, medida }
    const { error } = movimiento
      ? await supabase.from('movimientos').update(datos).eq('id', movimiento.id)
      : await supabase.from('movimientos').insert({ ...datos, gym_id: gymId })
    if (error) return fallo(error.code)
    alTerminar(true)
  }

  async function cambiarActivo() {
    if (!movimiento) return
    setOcupado(true)
    const { error } = await supabase.from('movimientos').update({ activo: !movimiento.activo }).eq('id', movimiento.id)
    if (error) return fallo(error.code)
    alTerminar(true)
  }

  async function borrar() {
    if (!movimiento) return
    setOcupado(true)
    const { error } = await supabase.from('movimientos').delete().eq('id', movimiento.id)
    setConfirmar(false)
    if (error) return fallo(error.code)
    alTerminar(true)
  }

  const claseSelect = 'h-11 rounded-[10px] border bg-background px-3 text-[15px] font-normal'

  return (
    <form onSubmit={guardar} className="flex flex-col gap-3 rounded-2xl border bg-card p-5">
      <h3 className="titulo text-xl">{t(movimiento ? 'movimientos.editarTitulo' : 'movimientos.nuevoTitulo')}</h3>
      <Campo
        etiqueta={t('movimientos.nombre')}
        placeholder={t('movimientos.nombreEjemplo')}
        required
        maxLength={80}
        value={nombre}
        onChange={(e) => setNombre(e.target.value)}
      />
      <div className="grid grid-cols-2 gap-3">
        <label className="flex flex-col gap-1.5 text-sm font-semibold">
          {t('movimientos.categoria')}
          <select value={categoria} onChange={(e) => setCategoria(e.target.value as CategoriaMovimiento)} className={claseSelect}>
            {CATEGORIAS_MOVIMIENTO.map((c) => (
              <option key={c} value={c}>
                {t(`movimientos.categorias.${c}`)}
              </option>
            ))}
          </select>
        </label>
        <label className="flex flex-col gap-1.5 text-sm font-semibold">
          {t('movimientos.medida')}
          <select value={medida} onChange={(e) => setMedida(e.target.value as Medida)} className={claseSelect}>
            {MEDIDAS.map((m) => (
              <option key={m} value={m}>
                {t(`movimientos.medidas.${m}`)}
              </option>
            ))}
          </select>
          <span className="text-xs font-normal text-muted-foreground">{t('movimientos.medidaAyuda')}</span>
        </label>
      </div>

      {aviso && <Aviso tipo="error">{t(`movimientos.avisos.${aviso}`)}</Aviso>}

      <div className="flex flex-wrap gap-2">
        <Button type="submit" className="h-11 rounded-xl font-bold" disabled={ocupado}>
          {t('movimientos.guardar')}
        </Button>
        <Button type="button" variant="outline" className="h-11 rounded-xl" onClick={() => alTerminar(false)}>
          {t('movimientos.cancelar')}
        </Button>
        {movimiento && (
          <Button type="button" variant="ghost" className="h-11 rounded-xl" disabled={ocupado} onClick={cambiarActivo}>
            {t(movimiento.activo ? 'movimientos.desactivar' : 'movimientos.reactivar')}
          </Button>
        )}
        {movimiento && admin && (
          <Button type="button" variant="ghost" className="h-11 rounded-xl text-destructive" onClick={() => setConfirmar(true)}>
            <Trash2 aria-hidden />
            {t('movimientos.borrar')}
          </Button>
        )}
      </div>
      {movimiento && confirmar && (
        <div className="flex flex-wrap items-center gap-2 rounded-xl border border-destructive/40 p-3">
          <span className="flex-1 text-sm">{t('movimientos.confirmarBorrar', { nombre: movimiento.nombre })}</span>
          <Button type="button" variant="outline" className="h-9 rounded-lg" onClick={() => setConfirmar(false)}>
            {t('movimientos.cancelar')}
          </Button>
          <Button type="button" variant="destructive" className="h-9 rounded-lg" disabled={ocupado} onClick={borrar}>
            {t('movimientos.borrar')}
          </Button>
        </div>
      )}
    </form>
  )
}
