import { CalendarDays, Eye, EyeOff, Megaphone, Trash2, Trophy } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'

import { Button } from '@/components/ui/button'
import { formatearDia, formatearFecha, formatearHora } from '@/i18n/formato'
import { supabase } from '@/lib/supabase'
import { cn } from '@/lib/utils'
import { useMembresia } from '@/sesion/contexto-membresia'
import { textoResultado } from '@/wod/resultado'

import { comoResultado, EMOJI, REACCIONES, type Publicacion, type Reaccion } from './muro'

const ICONO = { noticia: Megaphone, evento: CalendarDays, resultado: Trophy } as const

/**
 * Una publicación del muro: noticia, evento (con su fecha) o resultado
 * destacado (atleta, WOD y resultado). Abajo, las reacciones (F7-08). El admin
 * la oculta o la muestra; quien la publicó o el admin la borra.
 */
export function TarjetaPublicacion({ pub, alCambiar }: { pub: Publicacion; alCambiar: () => void }) {
  const { t } = useTranslation()
  const { id: yo, roles } = useMembresia()
  const admin = roles.includes('admin')
  const [reacciones, setReacciones] = useState(pub.reacciones)
  const [mia, setMia] = useState<Reaccion | null>(pub.mia)
  const [ocupado, setOcupado] = useState(false)
  const Icono = ICONO[pub.tipo]

  async function reaccionar(r: Reaccion) {
    if (ocupado || pub.oculta) return
    const nueva = mia === r ? null : r
    // Se ve al instante; si la base dice que no, se vuelve atrás.
    const antes = { reacciones, mia }
    setReacciones((x) => ({
      ...x,
      ...(mia ? { [mia]: x[mia] - 1 } : {}),
      ...(nueva ? { [nueva]: x[nueva] + (mia === nueva ? 0 : 1) } : {}),
    }))
    setMia(nueva)
    setOcupado(true)
    const { error } = await supabase.rpc('reaccionar', { p_publicacion_id: pub.id, p_tipo: nueva })
    setOcupado(false)
    if (error) {
      setReacciones(antes.reacciones)
      setMia(antes.mia)
    }
  }

  async function ocultar() {
    const { error } = await supabase.rpc('ocultar_publicacion', { p_publicacion_id: pub.id, p_oculta: !pub.oculta })
    if (!error) alCambiar()
  }

  async function borrar() {
    if (!window.confirm(t('muro.confirmarBorrar'))) return
    const { error } = await supabase.rpc('borrar_publicacion', { p_publicacion_id: pub.id })
    if (!error) alCambiar()
  }

  return (
    <article className={cn('flex flex-col gap-3 rounded-2xl border bg-card p-4', pub.oculta && 'border-dashed opacity-70')}>
      <header className="flex items-start gap-3">
        <span className="flex size-9 shrink-0 items-center justify-center rounded-full bg-primary/15 text-primary">
          <Icono aria-hidden className="size-5" />
        </span>
        <span className="flex flex-1 flex-col">
          <span className="text-sm font-semibold">{pub.autor ?? t('muro.staff')}</span>
          <span className="text-xs text-muted-foreground first-letter:uppercase">
            {t(`muro.tipos.${pub.tipo}`)} · {formatearFecha(new Date(pub.creado_en))}, {formatearHora(new Date(pub.creado_en))}
          </span>
        </span>
        {pub.oculta && (
          <span className="rounded-full border px-2 py-0.5 text-xs text-muted-foreground">{t('muro.oculta')}</span>
        )}
      </header>

      {pub.tipo === 'evento' && pub.fecha_evento && (
        <p className="flex items-center gap-2 self-start rounded-xl bg-primary/10 px-3 py-1.5 text-sm font-semibold first-letter:uppercase">
          <CalendarDays aria-hidden className="size-4 text-primary" />
          {formatearDia(pub.fecha_evento)}
        </p>
      )}

      {pub.resultado && (
        <div className="flex flex-col gap-0.5 rounded-xl border border-primary/40 bg-primary/5 p-3">
          <span className="text-xs font-semibold tracking-wide text-muted-foreground uppercase">
            {pub.resultado.wod}
            {pub.resultado.fecha && ` · ${formatearDia(pub.resultado.fecha)}`}
          </span>
          <span className="font-semibold">{pub.resultado.atleta ?? '—'}</span>
          <span className="titulo text-xl">{textoResultado(comoResultado(pub.resultado), pub.resultado.unidad_peso, t)}</span>
        </div>
      )}

      {pub.cuerpo && <p className="text-[15px] whitespace-pre-line">{pub.cuerpo}</p>}

      <footer className="flex flex-wrap items-center gap-2">
        <div className="flex gap-1.5" role="group" aria-label={t('muro.reacciones')}>
          {REACCIONES.map((r) => (
            <button
              key={r}
              type="button"
              aria-pressed={mia === r}
              aria-label={t(`muro.reaccion.${r}`, { count: reacciones[r] })}
              disabled={pub.oculta}
              onClick={() => void reaccionar(r)}
              className={cn(
                'flex h-9 items-center gap-1 rounded-full border px-3 text-sm',
                mia === r ? 'border-primary bg-primary/10 font-semibold' : 'text-muted-foreground',
              )}
            >
              <span aria-hidden>{EMOJI[r]}</span>
              {reacciones[r] > 0 && <span aria-hidden>{reacciones[r]}</span>}
            </button>
          ))}
        </div>
        <span className="flex-1" />
        {admin && (
          <Button
            variant="ghost"
            className="h-9 rounded-lg px-2 text-xs"
            onClick={() => void ocultar()}
            aria-label={t(pub.oculta ? 'muro.mostrar' : 'muro.ocultar')}
          >
            {pub.oculta ? <Eye aria-hidden /> : <EyeOff aria-hidden />}
            {t(pub.oculta ? 'muro.mostrar' : 'muro.ocultar')}
          </Button>
        )}
        {(admin || pub.autor_id === yo) && (
          <Button variant="ghost" className="size-9 p-0" aria-label={t('muro.borrar')} onClick={() => void borrar()}>
            <Trash2 aria-hidden />
          </Button>
        )}
      </footer>
    </article>
  )
}
