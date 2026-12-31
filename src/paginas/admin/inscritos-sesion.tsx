import { Check, HeartPulse, Search, UserPlus, UserX, X } from 'lucide-react'
import { useEffect, useState } from 'react'
import { useTranslation } from 'react-i18next'

import { Aviso } from '@/components/formulario'
import { Button } from '@/components/ui/button'
import { formatearFecha, formatearHora } from '@/i18n/formato'
import { supabase } from '@/lib/supabase'
import { cn } from '@/lib/utils'
import { explicarError } from '@/reservas/errores'
import { useMembresia } from '@/sesion/contexto-membresia'

import { InvitadosSesion, type Invitado } from './invitados-sesion'
import { NO_SHOW_HORAS_POR_DEFECTO } from './no-show'
import { ResultadosClase } from './resultados-clase'

/** F5-11: lo que el coach debe saber de un atleta en clase (alertas_sesion). */
type Alerta = { alerta: string | null; tiene_lesiones: boolean; tiene_condiciones: boolean }
type SesionBasica = { id: string; inicia_en: string; termina_en: string; cupo: number; estado: string }
type Persona = { id: string; nombre: string; apellidos: string | null; estado: string }
type Inscrito = {
  id: string
  miembro_id: string
  estado: string
  origen: string
  en_espera_desde: string | null
  asistencia_marcada_por: string | null
}

const CORTE_POR_DEFECTO = 15
/** F5-01: la lista se pasa desde 15 minutos antes hasta 2 días después del inicio (marcar_asistencia). */
const LISTA_DESDE_MIN = 15
const LISTA_HASTA_MS = 2 * 24 * 60 * 60_000
/** Cuántos atletas se muestran al buscar para agregar. */
const MAX_RESULTADOS = 6

const nombreCompleto = (p: Persona | undefined) => (p ? [p.nombre, p.apellidos].filter(Boolean).join(' ') : '—')

/** Quita tildes y mayúsculas, para buscar "jose" y encontrar "José". */
const normalizar = (texto: string) =>
  texto
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase()

/**
 * F3-09: quién va a una clase. Cualquier coach o el admin la ve, tenga o no
 * coach asignado, y puede reservar o cancelar a nombre de un atleta (cuando se
 * lo pide por mensaje). Las reglas son las del atleta: las aplica la base.
 *
 * F5-01: desde 15 minutos antes de la clase, el staff pasa lista: asistió o
 * no vino. Un no-show penaliza al atleta ese día (F5-03, en la base). Lo que
 * nadie marca pasa solo a no-show unas horas después del inicio (F5-02).
 *
 * F7-05: ya empezada la clase, debajo van los resultados que anotaron sus
 * atletas (los que no faltaron).
 */
export function InscritosSesion({
  sesion,
  avisos,
  alCambiar,
  compacto = false,
}: {
  sesion: SesionBasica
  /** Dentro de otra tarjeta (pantalla Hoy): sin marco ni fecha. */
  compacto?: boolean
  /** Sube con cada aviso de cupos en vivo (F3-08), para volver a cargar. */
  avisos: number
  alCambiar: () => void
}) {
  const { t } = useTranslation()
  const { gymId } = useMembresia()
  const [personas, setPersonas] = useState<Persona[] | null>(null)
  const [corte, setCorte] = useState(CORTE_POR_DEFECTO)
  const [horasNoShow, setHorasNoShow] = useState(NO_SHOW_HORAS_POR_DEFECTO)
  const [inscritos, setInscritos] = useState<Inscrito[] | null>(null)
  const [invitados, setInvitados] = useState<Invitado[] | null>(null)
  const [alertas, setAlertas] = useState<Map<string, Alerta>>(new Map())
  const [recargas, setRecargas] = useState(0)
  const [busqueda, setBusqueda] = useState('')
  const [confirmar, setConfirmar] = useState<string | null>(null)
  const [ocupado, setOcupado] = useState(false)
  const [mensaje, setMensaje] = useState<{ tipo: 'error' | 'ok'; texto: string } | null>(null)
  const [ahora] = useState(Date.now)

  useEffect(() => {
    let vigente = true
    Promise.all([
      supabase.from('miembros').select('id, nombre, apellidos, estado').eq('gym_id', gymId).order('nombre'),
      supabase.from('gyms').select('configuracion').eq('id', gymId).single(),
    ]).then(([m, g]) => {
      if (!vigente) return
      setPersonas(m.data ?? [])
      const config = (g.data?.configuracion ?? {}) as Record<string, unknown>
      setCorte(Number(config.corte_reserva_min ?? CORTE_POR_DEFECTO))
      setHorasNoShow(Number(config.no_show_auto_horas ?? NO_SHOW_HORAS_POR_DEFECTO))
    })
    return () => {
      vigente = false
    }
  }, [gymId])

  useEffect(() => {
    let vigente = true
    supabase
      .from('reservas')
      .select('id, miembro_id, estado, origen, en_espera_desde, asistencia_marcada_por')
      .eq('sesion_id', sesion.id)
      .neq('estado', 'cancelada')
      .order('creado_en')
      .then(({ data }) => vigente && setInscritos(data ?? []))
    supabase
      .from('invitados')
      .select('id, nombre, telefono, nota, estado')
      .eq('sesion_id', sesion.id)
      .neq('estado', 'quitado')
      .order('creado_en')
      .then(({ data }) => vigente && setInvitados(data ?? []))
    supabase.rpc('alertas_sesion', { p_sesion_id: sesion.id }).then(({ data }) => {
      if (vigente) setAlertas(new Map((data ?? []).map((a) => [a.miembro_id, a])))
    })
    return () => {
      vigente = false
    }
  }, [sesion.id, recargas, avisos])

  if (!personas || !inscritos || !invitados) return <div className="h-24" aria-busy="true" />

  const porId = new Map(personas.map((p) => [p.id, p]))
  const ocupan = inscritos.filter((r) => r.estado !== 'en_espera')
  const enEspera = inscritos
    .filter((r) => r.estado === 'en_espera')
    .sort((a, b) => (a.en_espera_desde ?? '').localeCompare(b.en_espera_desde ?? ''))
  const cancelada = sesion.estado === 'cancelada'
  const cerrada = ahora > Date.parse(sesion.inicia_en) - corte * 60_000
  const inicio = Date.parse(sesion.inicia_en)
  const pasaLista = !cancelada && ahora >= inicio - LISTA_DESDE_MIN * 60_000 && ahora <= inicio + LISTA_HASTA_MS
  const sinMarcar = ocupan.filter((r) => r.estado === 'reservada')
  const yaVan = new Set(inscritos.map((r) => r.miembro_id))
  const termino = normalizar(busqueda.trim())
  const resultados = termino
    ? personas
        .filter((p) => p.estado === 'activo' && !yaVan.has(p.id) && normalizar(nombreCompleto(p)).includes(termino))
        .slice(0, MAX_RESULTADOS)
    : []

  const terminar = (error: { hint?: string } | null, ok: string) => {
    setOcupado(false)
    setConfirmar(null)
    if (error) return setMensaje({ tipo: 'error', texto: explicarError(t, error.hint, corte) })
    setMensaje({ tipo: 'ok', texto: ok })
    setBusqueda('')
    setRecargas((n) => n + 1)
    alCambiar()
  }

  const agregar = (p: Persona) => {
    setOcupado(true)
    setMensaje(null)
    supabase
      .rpc('reservar_clase', { p_sesion_id: sesion.id, p_miembro_id: p.id })
      .then(({ error }) => terminar(error, t('inscritos.agregado', { nombre: nombreCompleto(p) })))
  }

  const marcar = (r: Inscrito, asistio: boolean) => {
    setOcupado(true)
    setMensaje(null)
    supabase.rpc('marcar_asistencia', { p_reserva_id: r.id, p_asistio: asistio }).then(({ error }) => {
      setOcupado(false)
      if (error) return setMensaje({ tipo: 'error', texto: t('inscritos.errorLista') })
      setRecargas((n) => n + 1)
      alCambiar()
    })
  }

  /** Marca como asistió a todos los que todavía no tienen marca. */
  const todosVinieron = async () => {
    setOcupado(true)
    setMensaje(null)
    for (const r of sinMarcar) {
      const { error } = await supabase.rpc('marcar_asistencia', { p_reserva_id: r.id, p_asistio: true })
      if (error) {
        setMensaje({ tipo: 'error', texto: t('inscritos.errorLista') })
        break
      }
    }
    setOcupado(false)
    setRecargas((n) => n + 1)
    alCambiar()
  }

  const cancelar = (r: Inscrito) => {
    setOcupado(true)
    setMensaje(null)
    supabase
      .rpc('cancelar_reserva', { p_reserva_id: r.id })
      .then(({ error }) => terminar(error, t('inscritos.cancelado', { nombre: nombreCompleto(porId.get(r.miembro_id)) })))
  }

  const fila = (r: Inscrito, i: number) => {
    const persona = porId.get(r.miembro_id)
    const alerta = alertas.get(r.miembro_id)
    const cancelable = !cancelada && !cerrada && (r.estado === 'reservada' || r.estado === 'en_espera')
    return (
      <li key={r.id} className="flex flex-col gap-2 border-b py-2 last:border-b-0">
        <div className="flex items-center gap-2">
          <span className="w-6 text-right text-xs text-muted-foreground">{i + 1}.</span>
          <span className="flex-1 text-sm font-semibold">{nombreCompleto(persona)}</span>
          {r.origen === 'coach' && (
            <span className="rounded-full border px-2 py-0.5 text-xs text-muted-foreground">
              {t('inscritos.porStaff')}
            </span>
          )}
          {r.origen === 'lista_espera' && r.estado !== 'en_espera' && (
            <span className="rounded-full border px-2 py-0.5 text-xs text-muted-foreground">
              {t('inscritos.deLaLista')}
            </span>
          )}
          {/* Lo cerró la tarea automática (F5-02, F5-12), no el staff. */}
          {(r.estado === 'no_show' || r.estado === 'asistio') && !r.asistencia_marcada_por && (
            <span className="rounded-full border px-2 py-0.5 text-xs text-muted-foreground">{t('inscritos.automatico')}</span>
          )}
          {!pasaLista && (r.estado === 'asistio' || r.estado === 'no_show') && (
            <span className="rounded-full border px-2 py-0.5 text-xs">{t(`inscritos.estado.${r.estado}`)}</span>
          )}
          {pasaLista && r.estado !== 'en_espera' && (
            <span className="flex gap-1" role="group" aria-label={t('inscritos.asistenciaDe', { nombre: nombreCompleto(persona) })}>
              <button
                type="button"
                disabled={ocupado}
                aria-pressed={r.estado === 'asistio'}
                onClick={() => marcar(r, true)}
                className={cn(
                  'flex h-8 items-center gap-1 rounded-lg border px-2 text-xs',
                  r.estado === 'asistio' ? 'border-exito bg-exito text-background' : 'text-muted-foreground',
                )}
              >
                <Check aria-hidden className="size-3.5" />
                {t('inscritos.asistio')}
              </button>
              <button
                type="button"
                disabled={ocupado}
                aria-pressed={r.estado === 'no_show'}
                onClick={() => marcar(r, false)}
                className={cn(
                  'flex h-8 items-center gap-1 rounded-lg border px-2 text-xs',
                  r.estado === 'no_show' ? 'border-destructive bg-destructive text-white' : 'text-muted-foreground',
                )}
              >
                <UserX aria-hidden className="size-3.5" />
                {t('inscritos.noVino')}
              </button>
            </span>
          )}
          {cancelable && confirmar !== r.id && (
            <Button
              variant="ghost"
              className="h-8 rounded-lg px-2 text-xs"
              disabled={ocupado}
              onClick={() => setConfirmar(r.id)}
            >
              <X aria-hidden />
              {t('inscritos.cancelar')}
            </Button>
          )}
        </div>
        {alerta && <AlertaSalud alerta={alerta} />}
        {confirmar === r.id && (
          <div className="flex flex-wrap items-center gap-2 pl-8">
            <span className="text-sm">{t('inscritos.confirmar', { nombre: nombreCompleto(persona) })}</span>
            <Button variant="outline" className="h-8 rounded-lg" disabled={ocupado} onClick={() => setConfirmar(null)}>
              {t('inscritos.no')}
            </Button>
            <Button
              variant="destructive"
              className="h-8 rounded-lg"
              disabled={ocupado}
              aria-busy={ocupado}
              onClick={() => cancelar(r)}
            >
              {t('inscritos.si')}
            </Button>
          </div>
        )}
      </li>
    )
  }

  return (
    <section className={cn('flex flex-col gap-3', !compacto && 'rounded-2xl border bg-card p-4')}>
      <div className="flex flex-col gap-0.5">
        <h3 className={cn('titulo', compacto ? 'text-lg' : 'text-xl')}>
          {t('inscritos.titulo', { n: ocupan.length + invitados.length, cupo: sesion.cupo })}
        </h3>
        {!compacto && (
          <p className="text-sm text-muted-foreground first-letter:uppercase">
            {formatearFecha(new Date(sesion.inicia_en))} · {formatearHora(new Date(sesion.inicia_en))}
          </p>
        )}
      </div>

      {pasaLista && ocupan.length > 0 && (
        <div className="flex flex-wrap items-center justify-between gap-2 rounded-xl bg-background/60 px-3 py-2 text-sm">
          <span>
            {sinMarcar.length === 0
              ? t('inscritos.listaCompleta')
              : t('inscritos.faltanPorMarcar', { count: sinMarcar.length })}
          </span>
          {sinMarcar.length > 0 && ahora < inicio + horasNoShow * 3_600_000 && (
            <span className="w-full text-xs text-muted-foreground order-last">
              {t('inscritos.seMarcaSolo', { hora: formatearHora(new Date(inicio + horasNoShow * 3_600_000)) })}
            </span>
          )}
          {sinMarcar.length > 0 && (
            <Button variant="outline" className="h-8 rounded-lg text-xs" disabled={ocupado} onClick={() => void todosVinieron()}>
              <Check aria-hidden />
              {t('inscritos.todosVinieron')}
            </Button>
          )}
        </div>
      )}

      {ocupan.length === 0 && invitados.length === 0 && (
        <p className="text-sm text-muted-foreground">{t('inscritos.nadie')}</p>
      )}
      {ocupan.length > 0 && <ol className="flex flex-col">{ocupan.map(fila)}</ol>}
      <InvitadosSesion
        sesionId={sesion.id}
        invitados={invitados}
        pasaLista={pasaLista}
        abierta={!cancelada && ahora < Date.parse(sesion.termina_en)}
        corte={corte}
        alCambiar={() => {
          setRecargas((n) => n + 1)
          alCambiar()
        }}
      />
      {!cancelada && ahora >= inicio && ocupan.length > 0 && (
        <ResultadosClase
          sesionId={sesion.id}
          nombres={
            new Map(
              ocupan.filter((r) => r.estado !== 'no_show').map((r) => [r.miembro_id, nombreCompleto(porId.get(r.miembro_id))]),
            )
          }
        />
      )}
      {pasaLista && ocupan.some((r) => r.estado === 'no_show') && (
        <p className="text-xs text-muted-foreground">{t('inscritos.noVinoAyuda')}</p>
      )}

      {enEspera.length > 0 && (
        <div className="flex flex-col gap-1">
          <h4 className="text-sm font-semibold">
            {t(cerrada ? 'inscritos.enEsperaCerrada' : 'inscritos.enEspera', { count: enEspera.length })}
          </h4>
          <ol className="flex flex-col">{enEspera.map(fila)}</ol>
        </div>
      )}

      {!cancelada && !cerrada && (
        <div className="flex flex-col gap-2">
          <label className="flex items-center gap-2 rounded-xl border bg-background px-3">
            <Search className="size-4 text-muted-foreground" aria-hidden />
            <span className="sr-only">{t('inscritos.buscar')}</span>
            <input
              type="search"
              value={busqueda}
              onChange={(e) => {
                setBusqueda(e.target.value)
                setMensaje(null)
              }}
              placeholder={t('inscritos.buscar')}
              className="h-11 flex-1 bg-transparent text-sm outline-none"
            />
          </label>
          {termino && resultados.length === 0 && (
            <p className="text-sm text-muted-foreground">{t('inscritos.sinResultados')}</p>
          )}
          {resultados.length > 0 && (
            <ul className="flex flex-col gap-1">
              {resultados.map((p) => (
                <li key={p.id}>
                  <button
                    type="button"
                    disabled={ocupado}
                    onClick={() => agregar(p)}
                    className={cn(
                      'flex w-full items-center gap-2 rounded-lg px-2 py-2 text-left text-sm hover:bg-background/60',
                      ocupado && 'opacity-60',
                    )}
                  >
                    <UserPlus className="size-4 text-primary" aria-hidden />
                    <span className="flex-1">{nombreCompleto(p)}</span>
                    <span className="text-xs text-muted-foreground">{t('inscritos.agregar')}</span>
                  </button>
                </li>
              ))}
            </ul>
          )}
          <p className="text-xs text-muted-foreground">{t('inscritos.ayuda')}</p>
        </div>
      )}
      {!cancelada && cerrada && <p className="text-sm text-muted-foreground">{t('inscritos.cerrada', { minutos: corte })}</p>}

      {mensaje && <Aviso tipo={mensaje.tipo}>{mensaje.texto}</Aviso>}
    </section>
  )
}

/**
 * F5-11: la alerta que el atleta escribió para el coach y, si su ficha tiene
 * lesiones o condiciones anotadas, que las tiene (sin mostrarlas: eso es la
 * ficha completa, que se audita).
 */
function AlertaSalud({ alerta }: { alerta: Alerta }) {
  const { t } = useTranslation()
  const anotadas = [
    alerta.tiene_lesiones && t('inscritos.alertaLesiones'),
    alerta.tiene_condiciones && t('inscritos.alertaCondiciones'),
  ].filter(Boolean)
  return (
    <p className="flex gap-1.5 pl-8 text-xs text-alerta">
      <HeartPulse aria-hidden className="mt-px size-3.5 shrink-0" />
      <span>
        <span className="sr-only">{t('inscritos.alertaSalud')}: </span>
        {alerta.alerta && <span className="font-semibold">{alerta.alerta}</span>}
        {alerta.alerta && anotadas.length > 0 && ' · '}
        {anotadas.length > 0 && t('inscritos.alertaFicha', { que: anotadas.join(t('inscritos.alertaY')) })}
      </span>
    </p>
  )
}
