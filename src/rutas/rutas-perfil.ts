import { useLocation } from 'react-router'

import { useGym } from './contexto-gym'
import { rutasAdmin, rutasAtleta } from './rutas'

/**
 * Las pantallas del perfil existen en la sección de atleta (/{gym}/profile) y
 * en la de staff (/{gym}/admin/profile), para que el coach y el admin editen su
 * perfil sin salir de la administración. Estas rutas siguen a la sección en
 * la que se está.
 */
export function useRutasPerfil() {
  const { slug } = useGym()
  const enAdmin = useLocation().pathname.startsWith(rutasAdmin.panel(slug))
  const r = enAdmin ? rutasAdmin : rutasAtleta
  return {
    perfil: r.perfil(slug),
    salud: r.salud(slug),
    contactos: r.contactos(slug),
    misDatos: r.misDatos(slug),
    consentimientos: r.consentimientos(slug),
  }
}
