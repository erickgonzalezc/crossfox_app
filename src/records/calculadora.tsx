import { Calculator } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'

import { Campo } from '@/components/formulario'
import type { Unidad } from '@/wod/wod'

const PORCENTAJES = [50, 55, 60, 65, 70, 75, 80, 85, 90, 95, 100] as const
/** Lo que se puede cargar en la barra: de 2.5 kg o 5 lb (un par de discos chicos). */
const SALTO: Record<Unidad, number> = { kg: 2.5, lb: 5 }

const redondear = (valor: number, salto: number) => Math.round(valor / salto) * salto
const numero = (v: number) => (Number.isInteger(v) ? String(v) : v.toFixed(1))

/**
 * F7-09: las cargas a partir del 1RM. Arranca con el mejor 1RM del atleta en
 * ese movimiento, pero se puede cambiar. Cada porcentaje va redondeado a lo
 * que se puede cargar en la barra y, al lado, el valor exacto.
 */
export function CalculadoraPorcentajes({ unoRm, unidad }: { unoRm: number | null; unidad: Unidad }) {
  const { t } = useTranslation()
  const [texto, setTexto] = useState(unoRm ? numero(Math.round(unoRm * 10) / 10) : '')
  const base = Number(texto.replace(',', '.'))
  const valido = Number.isFinite(base) && base > 0 && base < 100000

  return (
    <section className="flex flex-col gap-3 rounded-2xl border bg-card p-4">
      <h2 className="flex items-center gap-2 titulo text-xl">
        <Calculator aria-hidden className="size-5 text-primary" />
        {t('records.calculadora')}
      </h2>
      <Campo
        etiqueta={t('records.unoRm', { unidad })}
        ayuda={t(unoRm ? 'records.unoRmAyuda' : 'records.unoRmSinMarca')}
        type="number"
        inputMode="decimal"
        min={0}
        step="0.5"
        value={texto}
        onChange={(e) => setTexto(e.target.value)}
      />
      {valido && (
        <table className="w-full text-sm">
          <caption className="sr-only">{t('records.calculadora')}</caption>
          <thead>
            <tr className="text-xs text-muted-foreground">
              <th className="py-1 text-left font-normal">%</th>
              <th className="py-1 text-right font-normal">{t('records.carga', { unidad })}</th>
              <th className="py-1 text-right font-normal">{t('records.exacto')}</th>
            </tr>
          </thead>
          <tbody>
            {PORCENTAJES.map((p) => {
              const exacto = (base * p) / 100
              return (
                <tr key={p} className="border-t">
                  <td className="py-1.5 font-semibold">{p}%</td>
                  <td className="py-1.5 text-right font-semibold">
                    {numero(redondear(exacto, SALTO[unidad]))} {unidad}
                  </td>
                  <td className="py-1.5 text-right text-muted-foreground">{numero(exacto)}</td>
                </tr>
              )
            })}
          </tbody>
        </table>
      )}
      <p className="text-xs text-muted-foreground">{t('records.redondeo', { salto: SALTO[unidad], unidad })}</p>
    </section>
  )
}
