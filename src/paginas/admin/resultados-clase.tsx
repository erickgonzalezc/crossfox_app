import { RefreshCw, Trophy } from 'lucide-react'
import { useEffect, useState } from 'react'
import { useTranslation } from 'react-i18next'

import { Button } from '@/components/ui/button'
import { supabase } from '@/lib/supabase'
import { useMembresia } from '@/sesion/contexto-membresia'
import { COLUMNAS_RESULTADO, compararResultados, textoResultado, type Resultado } from '@/wod/resultado'

type WodClase = { id: string; titulo: string; formato: string; unidad_peso: string; tipo_clase_id: string | null }

/**
 * F7-05, bajo la lista de una clase: los resultados que anotaron los atletas
 * de esa clase en su WOD (el de su tipo de clase o, si no hay, el de todas),
 * ordenados como en la pizarra. Solo los ve el staff: la base no le entrega a
 * un atleta los de otro (F7-02).
 */
export function ResultadosClase({ sesionId, nombres }: { sesionId: string; nombres: Map<string, string> }) {
  const { t } = useTranslation()
  const { gymId } = useMembresia()
  const [wod, setWod] = useState<WodClase | null | undefined>(undefined)
  const [resultados, setResultados] = useState<(Resultado & { miembro_id: string })[] | null>(null)
  const [recargas, setRecargas] = useState(0)
  const ids = [...nombres.keys()]
  const clave = ids.sort().join(',')

  useEffect(() => {
    let vigente = true
    ;(async () => {
      const { data: sesion } = await supabase
        .from('sesiones')
        .select('fecha_local, tipo_clase_id')
        .eq('id', sesionId)
        .single()
      if (!sesion) return vigente && setWod(null)
      const { data: wods } = await supabase
        .from('wods')
        .select('id, titulo, formato, unidad_peso, tipo_clase_id')
        .eq('gym_id', gymId)
        .eq('fecha', sesion.fecha_local)
        .or(`tipo_clase_id.eq.${sesion.tipo_clase_id},tipo_clase_id.is.null`)
      const elegido =
        (wods ?? []).find((w) => w.tipo_clase_id === sesion.tipo_clase_id) ?? (wods ?? []).find((w) => !w.tipo_clase_id)
      if (!vigente) return
      setWod(elegido ?? null)
      if (!elegido || !clave) return setResultados([])
      const { data } = await supabase
        .from('resultados')
        .select(`${COLUMNAS_RESULTADO}, miembro_id`)
        .eq('wod_id', elegido.id)
        .in('miembro_id', clave.split(','))
      if (vigente) setResultados(data ?? [])
    })()
    return () => {
      vigente = false
    }
  }, [gymId, sesionId, clave, recargas])

  // Sin WOD ese día no hay nada que anotar: no se muestra.
  if (!wod || !resultados) return null

  const orden = [...(resultados ?? [])].sort(compararResultados(wod.formato))

  return (
    <div className="flex flex-col gap-2 rounded-xl border p-3">
      <div className="flex items-center justify-between gap-2">
        <h4 className="flex items-center gap-2 text-sm font-semibold">
          <Trophy aria-hidden className="size-4 text-primary" />
          {t('resultadosClase.titulo', { wod: wod.titulo })}
        </h4>
        <Button
          variant="ghost"
          className="size-8 p-0"
          aria-label={t('resultadosClase.actualizar')}
          title={t('resultadosClase.actualizar')}
          onClick={() => setRecargas((n) => n + 1)}
        >
          <RefreshCw aria-hidden />
        </Button>
      </div>
      <p className="text-xs text-muted-foreground">
        {t('resultadosClase.anotaron', { n: orden.length, total: nombres.size })}
      </p>
      {orden.length > 0 && (
        <ol className="flex flex-col">
          {orden.map((r, i) => (
            <li key={r.id} className="flex flex-col border-b py-1.5 last:border-b-0">
              <div className="flex items-baseline gap-2 text-sm">
                <span className="w-6 text-right text-xs text-muted-foreground">{i + 1}.</span>
                <span className="flex-1 font-semibold">{nombres.get(r.miembro_id) ?? '—'}</span>
                <span className="text-right">{textoResultado(r, wod.unidad_peso, t)}</span>
              </div>
              {r.notas && <p className="pl-8 text-xs whitespace-pre-line text-muted-foreground">{r.notas}</p>}
            </li>
          ))}
        </ol>
      )}
    </div>
  )
}
