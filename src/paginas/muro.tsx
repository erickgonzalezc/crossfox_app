import { CalendarDays, Megaphone } from 'lucide-react'
import { useEffect, useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'

import { AreaTexto, Aviso, Campo } from '@/components/formulario'
import { Button } from '@/components/ui/button'
import { fechaHoy } from '@/i18n/formato'
import { supabase } from '@/lib/supabase'
import { cn } from '@/lib/utils'
import { cargarMuro, POR_PAGINA, TEXTO_MAX, type Publicacion } from '@/muro/muro'
import { TarjetaPublicacion } from '@/muro/tarjeta-publicacion'
import { useMembresia } from '@/sesion/contexto-membresia'
import { esStaff } from '@/sesion/membresia'

/**
 * /{gym}/feed y /{gym}/admin/feed (F7-07): el muro del gym, de lo más nuevo a
 * lo más viejo. Coach y admin publican noticias y eventos aquí; los
 * resultados se destacan desde Clases → Resultados. Todos reaccionan (F7-08).
 */
export function Muro() {
  const { t } = useTranslation()
  const membresia = useMembresia()
  const staff = esStaff(membresia)
  const [publicaciones, setPublicaciones] = useState<Publicacion[] | null>(null)
  const [hayMas, setHayMas] = useState(false)
  const [error, setError] = useState(false)
  const [recargas, setRecargas] = useState(0)
  const [cargandoMas, setCargandoMas] = useState(false)

  useEffect(() => {
    let vigente = true
    cargarMuro(membresia.gymId)
      .then((p) => {
        if (!vigente) return
        setError(false)
        setPublicaciones(p)
        setHayMas(p.length === POR_PAGINA)
      })
      .catch(() => vigente && setError(true))
    return () => {
      vigente = false
    }
  }, [membresia.gymId, recargas])

  async function verMas() {
    if (!publicaciones?.length) return
    setCargandoMas(true)
    try {
      const mas = await cargarMuro(membresia.gymId, publicaciones[publicaciones.length - 1].creado_en)
      setPublicaciones([...publicaciones, ...mas])
      setHayMas(mas.length === POR_PAGINA)
    } catch {
      setError(true)
    }
    setCargandoMas(false)
  }

  const recargar = () => setRecargas((n) => n + 1)

  return (
    <section className="mx-auto flex w-full max-w-md flex-col gap-4">
      <h1 className="titulo text-[34px]">{t('pantallas.muro')}</h1>
      {staff && <Publicar alPublicar={recargar} />}

      {error && <Aviso tipo="error">{t('muro.errorCarga')}</Aviso>}
      {!publicaciones && !error && <div className="h-64" aria-busy="true" />}
      {publicaciones?.length === 0 && (
        <p className="rounded-2xl border bg-card p-5 text-sm text-muted-foreground">
          {t(staff ? 'muro.vacioStaff' : 'muro.vacio')}
        </p>
      )}
      {publicaciones?.map((p) => <TarjetaPublicacion key={p.id} pub={p} alCambiar={recargar} />)}
      {hayMas && (
        <Button variant="outline" className="h-11 rounded-xl" disabled={cargandoMas} onClick={() => void verMas()}>
          {t('muro.verMas')}
        </Button>
      )}
    </section>
  )
}

function Publicar({ alPublicar }: { alPublicar: () => void }) {
  const { t } = useTranslation()
  const { gymId } = useMembresia()
  const [hoy] = useState(fechaHoy)
  const [abierto, setAbierto] = useState(false)
  const [tipo, setTipo] = useState<'noticia' | 'evento'>('noticia')
  const [cuerpo, setCuerpo] = useState('')
  const [fecha, setFecha] = useState('')
  const [ocupado, setOcupado] = useState(false)
  const [aviso, setAviso] = useState<'fecha' | 'error' | 'ok' | null>(null)

  async function publicar(e: FormEvent) {
    e.preventDefault()
    if (!cuerpo.trim()) return
    if (tipo === 'evento' && !fecha) return setAviso('fecha')
    setOcupado(true)
    setAviso(null)
    const { error } = await supabase.rpc('publicar_en_muro', {
      p_gym_id: gymId,
      p_tipo: tipo,
      p_cuerpo: cuerpo.trim(),
      p_fecha_evento: tipo === 'evento' ? fecha : undefined,
    })
    setOcupado(false)
    if (error) return setAviso('error')
    setCuerpo('')
    setFecha('')
    setAviso('ok')
    setAbierto(false)
    alPublicar()
  }

  if (!abierto)
    return (
      <div className="flex flex-col gap-2">
        <Button className="h-11 rounded-xl" onClick={() => setAbierto(true)}>
          <Megaphone aria-hidden />
          {t('muro.publicar')}
        </Button>
        {aviso === 'ok' && <Aviso tipo="ok">{t('muro.publicado')}</Aviso>}
        <p className="text-xs text-muted-foreground">{t('muro.ayudaResultados')}</p>
      </div>
    )

  return (
    <form onSubmit={publicar} className="flex flex-col gap-3 rounded-2xl border bg-card p-4">
      <div className="grid grid-cols-2 gap-2" role="group" aria-label={t('muro.tipo')}>
        {(['noticia', 'evento'] as const).map((x) => (
          <button
            key={x}
            type="button"
            aria-pressed={tipo === x}
            onClick={() => setTipo(x)}
            className={cn(
              'flex h-10 items-center justify-center gap-2 rounded-xl border text-sm',
              tipo === x ? 'border-primary bg-primary/10 font-semibold' : 'text-muted-foreground',
            )}
          >
            {x === 'noticia' ? <Megaphone aria-hidden className="size-4" /> : <CalendarDays aria-hidden className="size-4" />}
            {t(`muro.tipos.${x}`)}
          </button>
        ))}
      </div>
      <AreaTexto
        etiqueta={t(tipo === 'evento' ? 'muro.textoEvento' : 'muro.texto')}
        maxLength={TEXTO_MAX}
        rows={4}
        value={cuerpo}
        onChange={(e) => setCuerpo(e.target.value)}
      />
      {tipo === 'evento' && (
        <Campo etiqueta={t('muro.fechaEvento')} type="date" min={hoy} value={fecha} onChange={(e) => setFecha(e.target.value)} />
      )}
      {aviso === 'fecha' && <Aviso tipo="error">{t('muro.faltaFecha')}</Aviso>}
      {aviso === 'error' && <Aviso tipo="error">{t('muro.errorPublicar')}</Aviso>}
      <div className="flex gap-2">
        <Button type="submit" className="h-11 flex-1 rounded-xl" disabled={ocupado || !cuerpo.trim()} aria-busy={ocupado}>
          {t('muro.publicar')}
        </Button>
        <Button type="button" variant="outline" className="h-11 rounded-xl" onClick={() => setAbierto(false)}>
          {t('muro.cancelar')}
        </Button>
      </div>
    </form>
  )
}
