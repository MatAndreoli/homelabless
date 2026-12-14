#!/usr/bin/env bash
# Restaura o backup do Nokori e valida o dump num PostgreSQL 18 temporário.
# Não mexe no banco real: aplicar é passo manual (ver nokori/README.md).
#   sudo restore.sh [DESTINO] [SNAPSHOT]
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../_lib/restore.sh"

# checar <contêiner> <dump>: sobe o dump no contêiner e confere se as migrations estão lá
checar() {
  local ct=$1 dump=$2 i n
  # o servidor temporário do initdb só escuta no socket; por TCP, só o definitivo responde
  for i in $(seq 60); do
    docker exec "$ct" pg_isready -h 127.0.0.1 -U postgres >/dev/null 2>&1 && break
    sleep 1
  done
  docker exec "$ct" pg_isready -h 127.0.0.1 -U postgres >/dev/null 2>&1 || return 1
  docker exec -i "$ct" sh -c 'cat > /tmp/nokori.dump' < "$dump" || return 1
  docker exec "$ct" createdb -U postgres nokori || return 1
  docker exec "$ct" pg_restore -U postgres -d nokori --no-owner --exit-on-error /tmp/nokori.dump || return 1
  n=$(docker exec "$ct" psql -U postgres -d nokori -tAc 'select count(*) from drizzle.__drizzle_migrations') || return 1
  case $n in ''|*[!0-9]*|0) return 1 ;; esac
}

validar() {
  local dump ct
  dump=$(achar nokori.dump)
  ct="nokori-restore-$$"
  docker run -d --rm --name "$ct" -e POSTGRES_PASSWORD=validacao postgres:18 >/dev/null \
    || die "não subiu o PostgreSQL temporário"
  # a subshell tem o seu trap: o contêiner sai no fim, em erro ou em sinal. O trap do chown
  # (de _lib/restore.sh) continua valendo no processo principal.
  (
    trap 'docker rm -f "$ct" >/dev/null 2>&1' EXIT
    trap 'exit 1' INT TERM HUP
    checar "$ct" "$dump"
  ) || die "nokori.dump não passou na validação"
}

restaurar nokori "$@"
