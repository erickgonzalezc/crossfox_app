import { Navigate, useLocation, useParams } from 'react-router'

import { filtrosAtletas } from './rutas'

/** Los parámetros que también cambiaron de nombre. */
const PARAMETROS: Record<string, string> = { codigo: 'code', fecha: 'date', ciclo: 'cycle', filtro: 'filter' }

function traducirBusqueda(search: string): string {
  const viejos = new URLSearchParams(search)
  const nuevos = new URLSearchParams()
  for (const [clave, valor] of viejos) {
    const nueva = PARAMETROS[clave] ?? clave
    // ?filtro=sin_venir → ?filter=not-coming
    const traducido = clave === 'filtro' ? (filtrosAtletas[valor as keyof typeof filtrosAtletas] ?? valor) : valor
    nuevos.append(nueva, traducido)
  }
  const texto = nuevos.toString()
  return texto ? `?${texto}` : ''
}

/** F0-15: lleva una dirección vieja en español (RUTAS_VIEJAS) a la nueva, con sus parámetros traducidos. */
export function Redirigir({ a }: { a: string }) {
  const { gym = '', id = '' } = useParams()
  const { search, hash } = useLocation()
  return <Navigate replace to={`/${gym}/${a.replace(':id', id)}${traducirBusqueda(search)}${hash}`} />
}
