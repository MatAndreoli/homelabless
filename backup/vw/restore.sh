#!/usr/bin/env bash
# Restaura o backup do Vaultwarden e confere o banco.
#   sudo restore.sh [DESTINO] [SNAPSHOT]
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../_lib/restore.sh"

validar() {
  local db
  db=$(achar db.sqlite3)
  sqlite_ok "$db"
}

restaurar vw "$@"
