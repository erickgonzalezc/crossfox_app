import { Check, Copy, KeyRound } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'

import { Aviso } from '@/components/formulario'
import { Button } from '@/components/ui/button'
import { supabase } from '@/lib/supabase'

type ErrorClave = 'es_admin' | 'otro_gym' | 'general'

/**
 * F1-18: el admin genera una contraseña temporal para un coach o atleta que
 * olvidó la suya. Se muestra una sola vez; al entrar con ella, la app le pide
 * a la persona poner la suya.
 */
export function ClaveTemporal({
  miembroId,
  nombre,
  pendiente,
  alCambiar,
}: {
  miembroId: string
  nombre: string
  /** Ya tiene una contraseña temporal que no ha cambiado. */
  pendiente: boolean
  alCambiar: () => void
}) {
  const { t } = useTranslation()
  const [paso, setPaso] = useState<'cerrado' | 'confirmar' | 'lista'>('cerrado')
  const [clave, setClave] = useState('')
  const [ocupado, setOcupado] = useState(false)
  const [error, setError] = useState<ErrorClave | null>(null)
  const [copiada, setCopiada] = useState(false)

  async function generar() {
    setOcupado(true)
    setError(null)
    const { data, error } = await supabase.rpc('generar_clave_temporal', { p_miembro_id: miembroId })
    setOcupado(false)
    if (error) {
      setError(error.hint === 'es_admin' || error.hint === 'otro_gym' ? error.hint : 'general')
      return
    }
    setClave(data)
    setCopiada(false)
    setPaso('lista')
    alCambiar()
  }

  async function copiar() {
    await navigator.clipboard.writeText(clave).then(
      () => setCopiada(true),
      () => setCopiada(false),
    )
  }

  if (paso === 'lista') {
    return (
      <div className="flex flex-col gap-3 rounded-xl border border-exito p-4">
        <p className="text-sm">{t('claveTemporal.lista', { nombre })}</p>
        <span className="font-mono text-2xl tracking-widest select-all">{clave}</span>
        <div className="flex flex-wrap gap-2">
          <Button className="h-11 rounded-xl font-bold" onClick={() => void copiar()}>
            {copiada ? <Check aria-hidden /> : <Copy aria-hidden />}
            {t(copiada ? 'claveTemporal.copiada' : 'claveTemporal.copiar')}
          </Button>
          <Button variant="ghost" className="h-11 rounded-xl" onClick={() => setPaso('cerrado')}>
            {t('claveTemporal.listo')}
          </Button>
        </div>
        <p className="text-xs text-muted-foreground">{t('claveTemporal.unaVez')}</p>
      </div>
    )
  }

  if (paso === 'confirmar') {
    return (
      <div className="flex flex-col gap-3 rounded-xl border p-4">
        <p className="text-sm">{t('claveTemporal.confirmar', { nombre })}</p>
        {error && <Aviso tipo="error">{t(`claveTemporal.errores.${error}`)}</Aviso>}
        <div className="flex flex-wrap gap-2">
          <Button className="h-11 rounded-xl font-bold" disabled={ocupado} onClick={() => void generar()}>
            <KeyRound aria-hidden />
            {t(ocupado ? 'auth.enviando' : 'claveTemporal.generar')}
          </Button>
          <Button
            variant="ghost"
            className="h-11 rounded-xl"
            onClick={() => {
              setPaso('cerrado')
              setError(null)
            }}
          >
            {t('claveTemporal.cancelar')}
          </Button>
        </div>
      </div>
    )
  }

  return (
    <div className="flex flex-wrap items-center gap-2">
      <Button variant="outline" className="h-9 rounded-full" onClick={() => setPaso('confirmar')}>
        <KeyRound aria-hidden />
        {t('claveTemporal.boton')}
      </Button>
      {pendiente && <span className="text-sm text-muted-foreground">{t('claveTemporal.sinCambiar')}</span>}
    </div>
  )
}
