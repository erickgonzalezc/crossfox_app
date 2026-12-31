import { ChevronLeft, Lock } from 'lucide-react'
import { useEffect, useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'

import { AreaTexto, Aviso, BotonPrincipal } from '@/components/formulario'
import { cargarMisConsentimientos } from '@/legal/consentimientos'
import { AceptarConsentimiento } from '@/legal/texto-consentimiento'
import { supabase } from '@/lib/supabase'
import { useGym } from '@/rutas/contexto-gym'
import { useRutasPerfil } from '@/rutas/rutas-perfil'
import { useMembresia } from '@/sesion/contexto-membresia'

type Ficha = {
  condiciones: string
  lesiones: string
  alergias: string
  medicamentos: string
  alerta_coach: string
}

const VACIA: Ficha = { condiciones: '', lesiones: '', alergias: '', medicamentos: '', alerta_coach: '' }

type Carga =
  | { estado: 'cargando' }
  | { estado: 'listo'; ficha: Ficha; existe: boolean; permiso: boolean }
  | { estado: 'error' }

/**
 * /{gym}/profile/health: el atleta llena y edita su ficha de salud. Solo la leen
 * él, el admin y los coaches de sus clases; cada lectura de ellos y cada
 * cambio quedan en la auditoría (docs/reglas-de-acceso.md).
 */
export function FichaSalud() {
  const { t } = useTranslation()
  const gym = useGym()
  const rutasPerfil = useRutasPerfil()
  const membresia = useMembresia()
  const [carga, setCarga] = useState<Carga>({ estado: 'cargando' })

  useEffect(() => {
    let vigente = true
    Promise.all([
      supabase
        .from('fichas_salud')
        .select('condiciones, lesiones, alergias, medicamentos, alerta_coach')
        .eq('miembro_id', membresia.id)
        .maybeSingle(),
      cargarMisConsentimientos(membresia.id),
    ])
      .then(([{ data, error }, mios]) => {
        if (!vigente) return
        if (error) setCarga({ estado: 'error' })
        else setCarga({ estado: 'listo', ficha: data ?? VACIA, existe: data !== null, permiso: !!mios.datos_salud })
      })
      .catch(() => vigente && setCarga({ estado: 'error' }))
    return () => {
      vigente = false
    }
  }, [membresia.id])

  return (
    <section className="mx-auto flex w-full max-w-md flex-col gap-5">
      <Link
        to={rutasPerfil.perfil}
        className="-mb-2 flex items-center gap-1 self-start text-sm font-semibold text-muted-foreground hover:text-foreground"
      >
        <ChevronLeft className="size-4" aria-hidden />
        {t('pantallas.perfil')}
      </Link>
      <h1 className="titulo text-[34px]">{t('salud.titulo')}</h1>
      <p className="flex gap-2 text-sm text-muted-foreground">
        <Lock className="mt-0.5 size-4 shrink-0" aria-hidden />
        {t('salud.privacidad', { gym: gym.nombre })}
      </p>
      {carga.estado === 'cargando' && <div className="h-96" aria-busy="true" />}
      {carga.estado === 'error' && <Aviso tipo="error">{t('salud.errorCargar')}</Aviso>}
      {/* Sin el permiso de datos de salud vigente (F1-08), la base no deja guardar la ficha. */}
      {carga.estado === 'listo' && !carga.permiso && (
        <AceptarConsentimiento tipo="datos_salud" alAceptar={() => setCarga({ ...carga, permiso: true })} />
      )}
      {carga.estado === 'listo' && carga.permiso && <FormularioSalud inicial={carga.ficha} existe={carga.existe} />}
    </section>
  )
}

function FormularioSalud({ inicial, existe }: { inicial: Ficha; existe: boolean }) {
  const { t } = useTranslation()
  const membresia = useMembresia()
  const [ficha, setFicha] = useState(inicial)
  const [guardada, setGuardada] = useState(existe)
  const [guardando, setGuardando] = useState(false)
  const [aviso, setAviso] = useState<'guardado' | 'error' | null>(null)

  const cambiar = (campo: keyof Ficha) => (e: { target: { value: string } }) => {
    setFicha({ ...ficha, [campo]: e.target.value })
    setAviso(null)
  }

  async function guardar(evento: FormEvent) {
    evento.preventDefault()
    setGuardando(true)
    setAviso(null)
    const datos = {
      condiciones: ficha.condiciones.trim(),
      lesiones: ficha.lesiones.trim(),
      alergias: ficha.alergias.trim(),
      medicamentos: ficha.medicamentos.trim(),
      alerta_coach: ficha.alerta_coach.trim(),
    }
    // Sin upsert: el atleta solo puede cambiar los textos, no el dueño de la ficha.
    const { error } = guardada
      ? await supabase.from('fichas_salud').update(datos).eq('miembro_id', membresia.id)
      : await supabase.from('fichas_salud').insert({ ...datos, miembro_id: membresia.id, gym_id: membresia.gymId })
    if (!error) setGuardada(true)
    setAviso(error ? 'error' : 'guardado')
    setGuardando(false)
  }

  const campos = [
    ['condiciones', 'condiciones'],
    ['lesiones', 'lesiones'],
    ['alergias', 'alergias'],
    ['medicamentos', 'medicamentos'],
  ] as const

  return (
    <form onSubmit={guardar} className="flex flex-col gap-4 rounded-2xl border bg-card p-5">
      {campos.map(([campo, texto]) => (
        <AreaTexto
          key={campo}
          etiqueta={t(`salud.${texto}`)}
          placeholder={t(`salud.${texto}Ejemplo`)}
          maxLength={1000}
          value={ficha[campo]}
          onChange={cambiar(campo)}
        />
      ))}
      <AreaTexto
        etiqueta={t('salud.alertaCoach')}
        ayuda={t('salud.alertaCoachAyuda')}
        placeholder={t('salud.alertaCoachEjemplo')}
        rows={2}
        maxLength={140}
        value={ficha.alerta_coach}
        onChange={cambiar('alerta_coach')}
      />
      <p className="text-xs text-muted-foreground">{t('salud.vacio')}</p>
      {aviso === 'guardado' && <Aviso tipo="ok">{t('salud.guardado')}</Aviso>}
      {aviso === 'error' && <Aviso tipo="error">{t('salud.errorGuardar')}</Aviso>}
      <BotonPrincipal type="submit" ocupado={guardando} textoOcupado={t('auth.enviando')}>
        {t('salud.guardar')}
      </BotonPrincipal>
    </form>
  )
}
