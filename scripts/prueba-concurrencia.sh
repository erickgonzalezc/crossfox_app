#!/usr/bin/env bash
# F5-10: dos cancelaciones a la vez no promueven dos veces a la misma persona.
# Corre contra la base temporal del CI (npx supabase db start), con dos
# conexiones de psql al mismo tiempo. Nunca contra dev ni prod: guarda datos.
set -euo pipefail

BASE="${BASE_LOCAL:-postgresql://postgres:postgres@127.0.0.1:54322/postgres}"
DIR="$(cd "$(dirname "$0")/concurrencia" && pwd)"

case "$BASE" in
  *127.0.0.1*|*localhost*) ;;
  *) echo "Solo corre contra la base local" >&2; exit 1 ;;
esac

psql "$BASE" -v ON_ERROR_STOP=1 -q -f "$DIR/datos.sql"

usuario() { echo "00000000-0000-0000-0000-00000000c0$1"; }
reserva() { echo "00000000-0000-0000-0000-0000000f00$1"; }

# Cada par: la primera cancela y espera 2 segundos antes de confirmar; la
# segunda llega en medio y tiene que esperar o saltarse a quien está ocupado.
a_la_vez() {
  psql "$BASE" -q -v usuario="$(usuario "$1")" -v reserva="$(reserva "$2")" -v espera=2 -f "$DIR/cancelar.sql" &
  local primera=$!
  sleep 0.5
  psql "$BASE" -q -v usuario="$(usuario "$3")" -v reserva="$(reserva "$4")" -v espera=0 -f "$DIR/cancelar.sql"
  wait "$primera"
}

echo "Escenario 1: dos cancelaciones en la misma clase"
a_la_vez 01 11 02 12
echo "Escenario 2: dos cancelaciones en clases del mismo día"
a_la_vez 05 25 06 36

psql "$BASE" -v ON_ERROR_STOP=1 -q -f "$DIR/revisar.sql"
