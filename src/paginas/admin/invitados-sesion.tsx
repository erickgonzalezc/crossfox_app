import { Check, Phone, UserPlus, UserX, X } from 'lucide-react'
import { useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'

import { AreaTexto, Aviso, Campo } from '@/components/formulario'
import { Button } from '@/components/ui/button'
import { supabase } from '@/lib/supabase'
import { cn } from '@/lib/utils'
import { explicarError } from '@/reservas/errores'

export type Invitado = { id: string; nombre: string; telefono: string; nota: string; estado: string }

/**
 * F6-11: los invitados a una clase de prueba. Decisión del dueño del gym
 * (2026-12-30): sin formulario público; el interesado escribe por WhatsApp y
 * el coach o el admin lo agrega aquí a la clase que escogió. Ocupa un lugar
 * del cupo, se le pasa lista (sin penalización si no viene) y al quitarlo el
 * lugar se libera para la lista de espera. Lo decide la base.
 */
export function InvitadosSesion({
  sesionId,
  invitados,
  pasaLista,
  abierta,
  corte,
  alCambiar,
}: {
  sesionId: string
  invitados: Invitado[]
  /** Desde 15 minutos antes hasta 2 días después del inicio. */
  pasaLista: boolean
  /** No cancelada y sin terminar: se puede agregar y quitar. */
  abierta: boolean
  corte: number
  alCambiar: () => void
}) {
  const { t } = useTranslation()
  const [formulario, setFormulario] = useState(false)
  const [nombre, setNombre] = useState('')
  const [telefono, setTelefono] = useState('')
  const [nota, setNota] = useState('')
  const [confirmar, setConfirmar] = useState<string | null>(null)
  const [ocupado, setOcupado] = useState(false)
  const [mensaje, setMensaje] = useState<{ tipo: 'error' | 'ok'; texto: string } | null>(null)

  const explicar = (hint: string | undefined) =>
    hint === 'ya_paso' ? t('invitados.yaPaso') : explicarError(t, hint, corte)

  async function agregar(evento: FormEvent) {
    evento.preventDefault()
    setOcupado(true)
    setMensaje(null)
    const { error } = await supabase.rpc('agregar_invitado', {
      p_sesion_id: sesionId,
      p_nombre: nombre.trim(),
      p_telefono: telefono.trim(),
      p_nota: nota.trim(),
    })
    setOcupado(false)
    if (error) return setMensaje({ tipo: 'error', texto: explicar(error.hint) })
    setMensaje({ tipo: 'ok', texto: t('invitados.agregado', { nombre: nombre.trim() }) })
    setNombre('')
    setTelefono('')
    setNota('')
    setFormulario(false)
    alCambiar()
  }

  async function marcar(i: Invitado, vino: boolean) {
    setOcupado(true)
    setMensaje(null)
    const { error } = await supabase.rpc('marcar_invitado', { p_invitado_id: i.id, p_vino: vino })
    setOcupado(false)
    if (error) return setMensaje({ tipo: 'error', texto: t('inscritos.errorLista') })
    alCambiar()
  }

  async function quitar(i: Invitado) {
    setOcupado(true)
    setMensaje(null)
    const { error } = await supabase.rpc('quitar_invitado', { p_invitado_id: i.id })
    setOcupado(false)
    setConfirmar(null)
    if (error) return setMensaje({ tipo: 'error', texto: explicar(error.hint) })
    setMensaje({ tipo: 'ok', texto: t('invitados.quitado', { nombre: i.nombre }) })
    alCambiar()
  }

  if (invitados.length === 0 && !abierta) return null

  return (
    <div className="flex flex-col gap-2">
      {invitados.length > 0 && (
        <>
          <h4 className="text-sm font-semibold">{t('invitados.titulo', { count: invitados.length })}</h4>
          <ul className="flex flex-col">
            {invitados.map((i) => (
              <li key={i.id} className="flex flex-col gap-1 border-b py-2 last:border-b-0">
                <div className="flex flex-wrap items-center gap-2">
                  <span className="flex-1 text-sm font-semibold">{i.nombre}</span>
                  <span className="rounded-full border border-info px-2 py-0.5 text-xs text-info">
                    {t('invitados.etiqueta')}
                  </span>
                  {!pasaLista && i.estado !== 'reservado' && (
                    <span className="rounded-full border px-2 py-0.5 text-xs">{t(i.estado === 'asistio' ? 'invitados.estado.asistio' : 'invitados.estado.no_vino')}</span>
                  )}
                  {pasaLista && (
                    <span className="flex gap-1" role="group" aria-label={t('inscritos.asistenciaDe', { nombre: i.nombre })}>
                      <button
                        type="button"
                        disabled={ocupado}
                        aria-pressed={i.estado === 'asistio'}
                        onClick={() => void marcar(i, true)}
                        className={cn(
                          'flex h-8 items-center gap-1 rounded-lg border px-2 text-xs',
                          i.estado === 'asistio' ? 'border-exito bg-exito text-background' : 'text-muted-foreground',
                        )}
                      >
                        <Check aria-hidden className="size-3.5" />
                        {t('inscritos.asistio')}
                      </button>
                      <button
                        type="button"
                        disabled={ocupado}
                        aria-pressed={i.estado === 'no_vino'}
                        onClick={() => void marcar(i, false)}
                        className={cn(
                          'flex h-8 items-center gap-1 rounded-lg border px-2 text-xs',
                          i.estado === 'no_vino' ? 'border-destructive bg-destructive text-white' : 'text-muted-foreground',
                        )}
                      >
                        <UserX aria-hidden className="size-3.5" />
                        {t('inscritos.noVino')}
                      </button>
                    </span>
                  )}
                  {abierta && confirmar !== i.id && (
                    <Button
                      variant="ghost"
                      className="h-8 rounded-lg px-2 text-xs"
                      disabled={ocupado}
                      onClick={() => setConfirmar(i.id)}
                    >
                      <X aria-hidden />
                      {t('invitados.quitar')}
                    </Button>
                  )}
                </div>
                {(i.telefono || i.nota) && (
                  <span className="flex flex-wrap gap-x-3 text-xs text-muted-foreground">
                    {i.telefono && (
                      <a href={`tel:${i.telefono.replace(/[^\d+]/g, '')}`} className="flex items-center gap-1 underline">
                        <Phone aria-hidden className="size-3" />
                        {i.telefono}
                      </a>
                    )}
                    {i.nota && <span>{i.nota}</span>}
                  </span>
                )}
                {confirmar === i.id && (
                  <div className="flex flex-wrap items-center gap-2">
                    <span className="text-sm">{t('invitados.confirmarQuitar', { nombre: i.nombre })}</span>
                    <Button variant="outline" className="h-8 rounded-lg" disabled={ocupado} onClick={() => setConfirmar(null)}>
                      {t('inscritos.no')}
                    </Button>
                    <Button
                      variant="destructive"
                      className="h-8 rounded-lg"
                      disabled={ocupado}
                      aria-busy={ocupado}
                      onClick={() => void quitar(i)}
                    >
                      {t('invitados.siQuitar')}
                    </Button>
                  </div>
                )}
              </li>
            ))}
          </ul>
        </>
      )}

      {abierta && !formulario && (
        <Button
          variant="outline"
          className="h-10 self-start rounded-xl"
          onClick={() => {
            setFormulario(true)
            setMensaje(null)
          }}
        >
          <UserPlus aria-hidden />
          {t('invitados.agregar')}
        </Button>
      )}
      {abierta && formulario && (
        <form onSubmit={agregar} className="flex flex-col gap-3 rounded-xl border bg-background/60 p-3">
          <Campo
            etiqueta={t('invitados.nombre')}
            required
            minLength={2}
            maxLength={80}
            autoComplete="off"
            value={nombre}
            onChange={(e) => setNombre(e.target.value)}
          />
          <Campo
            etiqueta={t('invitados.telefono')}
            type="tel"
            maxLength={30}
            autoComplete="off"
            value={telefono}
            onChange={(e) => setTelefono(e.target.value)}
          />
          <AreaTexto
            etiqueta={t('invitados.nota')}
            placeholder={t('invitados.notaEjemplo')}
            rows={2}
            maxLength={200}
            value={nota}
            onChange={(e) => setNota(e.target.value)}
          />
          <p className="text-xs text-muted-foreground">{t('invitados.ayuda')}</p>
          <div className="flex gap-2">
            <Button type="submit" className="h-10 rounded-xl font-bold" disabled={ocupado || nombre.trim().length < 2}>
              {t(ocupado ? 'auth.enviando' : 'invitados.guardar')}
            </Button>
            <Button type="button" variant="ghost" className="h-10 rounded-xl" onClick={() => setFormulario(false)}>
              {t('invitados.cancelar')}
            </Button>
          </div>
        </form>
      )}

      {mensaje && <Aviso tipo={mensaje.tipo}>{mensaje.texto}</Aviso>}
    </div>
  )
}
