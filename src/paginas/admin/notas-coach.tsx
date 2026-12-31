import { Lock, Pencil, Trash2 } from 'lucide-react'
import { useEffect, useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'

import { AreaTexto, Aviso } from '@/components/formulario'
import { Button } from '@/components/ui/button'
import { formatearFecha } from '@/i18n/formato'
import { supabase } from '@/lib/supabase'
import { useMembresia } from '@/sesion/contexto-membresia'

type Nota = {
  id: string
  cuerpo: string
  autor_id: string | null
  creado_en: string
  actualizado_en: string
  autor: { nombre: string; apellidos: string | null } | null
}

/** Tope de la base (migración 20261231130000_constancia_y_notas). */
const NOTA_MAX = 1000

/**
 * F7-11, al abrir un atleta en Atletas: las notas privadas del staff sobre él
 * (lesiones viejas, cómo escalarlo, lo que conversaron). Las leen todos los
 * coaches y el admin; el atleta nunca. Quien la escribió o el admin la
 * corrige o la borra.
 */
export function NotasCoach({ miembroId }: { miembroId: string }) {
  const { t } = useTranslation()
  const { id: yo, roles } = useMembresia()
  const admin = roles.includes('admin')
  const [notas, setNotas] = useState<Nota[] | null>(null)
  const [recargas, setRecargas] = useState(0)
  const [texto, setTexto] = useState('')
  const [editando, setEditando] = useState<Nota | null>(null)
  const [ocupado, setOcupado] = useState(false)
  const [error, setError] = useState(false)

  useEffect(() => {
    let vigente = true
    supabase
      .from('notas_coach')
      .select('id, cuerpo, autor_id, creado_en, actualizado_en, autor:miembros!notas_coach_gym_id_autor_id_fkey(nombre, apellidos)')
      .eq('miembro_id', miembroId)
      .order('creado_en', { ascending: false })
      .then(({ data }) => vigente && setNotas(data ?? []))
    return () => {
      vigente = false
    }
  }, [miembroId, recargas])

  async function guardar(e: FormEvent) {
    e.preventDefault()
    if (!texto.trim()) return
    setOcupado(true)
    setError(false)
    const { error: fallo } = await supabase.rpc('guardar_nota_coach', {
      p_miembro_id: miembroId,
      p_cuerpo: texto.trim(),
      p_nota_id: editando?.id,
    })
    setOcupado(false)
    if (fallo) return setError(true)
    setTexto('')
    setEditando(null)
    setRecargas((n) => n + 1)
  }

  async function borrar(n: Nota) {
    if (!window.confirm(t('notasCoach.confirmarBorrar'))) return
    const { error: fallo } = await supabase.rpc('borrar_nota_coach', { p_nota_id: n.id })
    if (fallo) setError(true)
    else setRecargas((x) => x + 1)
  }

  return (
    <div className="flex flex-col gap-2 rounded-xl border bg-background/60 p-3">
      <h4 className="flex items-center gap-2 text-sm font-semibold">
        <Lock aria-hidden className="size-4 text-muted-foreground" />
        {t('notasCoach.titulo')}
      </h4>
      <p className="text-xs text-muted-foreground">{t('notasCoach.ayuda')}</p>

      {notas === null && <div className="h-10" aria-busy="true" />}
      {notas && notas.length > 0 && (
        <ul className="flex flex-col divide-y">
          {notas.map((n) => {
            const mia = n.autor_id === yo
            const autor = n.autor ? [n.autor.nombre, n.autor.apellidos].filter(Boolean).join(' ') : t('notasCoach.sinAutor')
            return (
              <li key={n.id} className="flex items-start gap-2 py-2">
                <span className="flex flex-1 flex-col gap-0.5">
                  <span className="text-sm whitespace-pre-line">{n.cuerpo}</span>
                  <span className="text-xs text-muted-foreground">
                    {autor} · {formatearFecha(new Date(n.creado_en))}
                    {n.actualizado_en !== n.creado_en && ` · ${t('notasCoach.editada')}`}
                  </span>
                </span>
                {(mia || admin) && (
                  <span className="flex shrink-0">
                    <Button
                      variant="ghost"
                      className="size-8 p-0"
                      aria-label={t('notasCoach.editar')}
                      onClick={() => {
                        setEditando(n)
                        setTexto(n.cuerpo)
                      }}
                    >
                      <Pencil aria-hidden />
                    </Button>
                    <Button variant="ghost" className="size-8 p-0" aria-label={t('notasCoach.borrar')} onClick={() => void borrar(n)}>
                      <Trash2 aria-hidden />
                    </Button>
                  </span>
                )}
              </li>
            )
          })}
        </ul>
      )}

      <form onSubmit={guardar} className="flex flex-col gap-2">
        <AreaTexto
          etiqueta={t(editando ? 'notasCoach.corregir' : 'notasCoach.nueva')}
          maxLength={NOTA_MAX}
          rows={2}
          value={texto}
          onChange={(e) => setTexto(e.target.value)}
        />
        {error && <Aviso tipo="error">{t('notasCoach.error')}</Aviso>}
        <div className="flex gap-2">
          <Button type="submit" className="h-9 rounded-lg" disabled={ocupado || !texto.trim()} aria-busy={ocupado}>
            {t(editando ? 'notasCoach.guardarCambios' : 'notasCoach.guardar')}
          </Button>
          {editando && (
            <Button
              type="button"
              variant="outline"
              className="h-9 rounded-lg"
              onClick={() => {
                setEditando(null)
                setTexto('')
              }}
            >
              {t('notasCoach.cancelar')}
            </Button>
          )}
        </div>
      </form>
    </div>
  )
}
