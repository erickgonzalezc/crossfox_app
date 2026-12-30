import { Megaphone, Trash2 } from 'lucide-react'
import { useEffect, useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'

import { AreaTexto, Aviso, Campo } from '@/components/formulario'
import { Button } from '@/components/ui/button'
import { fechaHoy, formatearDia } from '@/i18n/formato'
import { supabase } from '@/lib/supabase'
import { cn } from '@/lib/utils'
import { useMembresia } from '@/sesion/contexto-membresia'

type Anuncio = { id: string; titulo: string; mensaje: string; hasta: string | null }

/** Topes de la base (migración 20261230120000_anuncios). */
const TITULO_MAX = 80
const MENSAJE_MAX = 500

/**
 * F6-08, en Gestión: el admin publica un anuncio (título, mensaje y, si
 * quiere, el último día que se ve) y quita los que ya no sirven. Se ven
 * arriba de Inicio y de Hoy (AnunciosDelGym).
 */
export function AnunciosAdmin() {
  const { t } = useTranslation()
  const { gymId } = useMembresia()
  const [hoy] = useState(fechaHoy)
  const [anuncios, setAnuncios] = useState<Anuncio[] | null>(null)
  const [titulo, setTitulo] = useState('')
  const [mensaje, setMensaje] = useState('')
  const [hasta, setHasta] = useState('')
  const [ocupado, setOcupado] = useState(false)
  const [aviso, setAviso] = useState<'ok' | 'fecha' | 'error' | null>(null)
  const [recargas, setRecargas] = useState(0)

  useEffect(() => {
    let vigente = true
    supabase
      .from('anuncios')
      .select('id, titulo, mensaje, hasta')
      .eq('gym_id', gymId)
      .order('creado_en', { ascending: false })
      .limit(20)
      .then(({ data }) => vigente && setAnuncios(data ?? []))
    return () => {
      vigente = false
    }
  }, [gymId, recargas])

  async function publicar(evento: FormEvent) {
    evento.preventDefault()
    setOcupado(true)
    setAviso(null)
    const { error } = await supabase.rpc('publicar_anuncio', {
      p_gym_id: gymId,
      p_titulo: titulo.trim(),
      p_mensaje: mensaje.trim(),
      p_hasta: hasta || undefined,
    })
    setOcupado(false)
    if (error) {
      setAviso(error.hint === 'fecha_invalida' ? 'fecha' : 'error')
      return
    }
    setTitulo('')
    setMensaje('')
    setHasta('')
    setAviso('ok')
    setRecargas((r) => r + 1)
  }

  async function quitar(anuncio: Anuncio) {
    if (!window.confirm(t('anuncios.confirmarQuitar', { titulo: anuncio.titulo }))) return
    const { error } = await supabase.rpc('quitar_anuncio', { p_anuncio_id: anuncio.id })
    if (error) setAviso('error')
    else setRecargas((r) => r + 1)
  }

  return (
    <section className="flex max-w-xl flex-col gap-4 rounded-2xl border bg-card p-5">
      <div className="flex flex-col gap-1">
        <h2 className="titulo text-2xl">{t('anuncios.titulo')}</h2>
        <p className="text-sm text-muted-foreground">{t('anuncios.detalle')}</p>
      </div>

      {anuncios && anuncios.length === 0 && <p className="text-sm text-muted-foreground">{t('anuncios.ninguno')}</p>}
      {anuncios && anuncios.length > 0 && (
        <ul className="flex flex-col divide-y">
          {anuncios.map((a) => {
            const terminado = a.hasta !== null && a.hasta < hoy
            return (
              <li key={a.id} className={cn('flex items-start gap-3 py-2.5 text-sm', terminado && 'opacity-70')}>
                <span className="flex min-w-0 flex-1 flex-col gap-0.5">
                  <span className="font-semibold">{a.titulo}</span>
                  {a.mensaje && <span className="whitespace-pre-line text-muted-foreground">{a.mensaje}</span>}
                  <span className={cn('text-xs', terminado ? 'text-muted-foreground' : 'text-info')}>
                    {a.hasta
                      ? t(terminado ? 'anuncios.termino' : 'anuncios.hasta', { fecha: formatearDia(a.hasta) })
                      : t('anuncios.sinFin')}
                  </span>
                </span>
                <Button variant="ghost" className="h-9 rounded-xl" onClick={() => void quitar(a)}>
                  <Trash2 aria-hidden />
                  {t('anuncios.quitar')}
                </Button>
              </li>
            )
          })}
        </ul>
      )}

      <form onSubmit={publicar} className="flex flex-col gap-3 border-t pt-4">
        <Campo
          etiqueta={t('anuncios.campoTitulo')}
          placeholder={t('anuncios.tituloEjemplo')}
          required
          minLength={2}
          maxLength={TITULO_MAX}
          value={titulo}
          onChange={(e) => setTitulo(e.target.value)}
        />
        <AreaTexto
          etiqueta={t('anuncios.campoMensaje')}
          maxLength={MENSAJE_MAX}
          value={mensaje}
          onChange={(e) => setMensaje(e.target.value)}
        />
        <div className="sm:w-52">
          <Campo
            etiqueta={t('anuncios.campoHasta')}
            ayuda={t('anuncios.hastaAyuda')}
            type="date"
            min={hoy}
            value={hasta}
            onChange={(e) => setHasta(e.target.value)}
          />
        </div>
        <Button type="submit" className="h-11 self-start rounded-xl font-bold" disabled={ocupado || titulo.trim().length < 2}>
          <Megaphone aria-hidden />
          {t(ocupado ? 'auth.enviando' : 'anuncios.publicar')}
        </Button>
      </form>

      {aviso === 'ok' && (
        <p role="status" className="text-sm text-exito">
          {t('anuncios.publicado')}
        </p>
      )}
      {aviso === 'fecha' && <Aviso tipo="error">{t('anuncios.fechaInvalida')}</Aviso>}
      {aviso === 'error' && <Aviso tipo="error">{t('anuncios.error')}</Aviso>}
    </section>
  )
}
