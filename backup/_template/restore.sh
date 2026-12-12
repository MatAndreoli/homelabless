#!/usr/bin/env bash
# Restaura o backup e valida. Ajuste validar() ao tipo de dado.
#   sudo restore.sh [DESTINO] [SNAPSHOT]
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../_lib/restore.sh"

validar() {
  # A parte comum já confere que veio pelo menos um arquivo. Exemplos:
  #   db=$(achar db.sqlite3); sqlite_ok "$db"                    # SQLite
  #   zip=$(achar dados.zip); unzip -tq "$zip" || die "corrompido"  # zip
  #   dump=$(achar dump.sql); grep -q "dump complete" "$dump" || die "dump incompleto"
  :
}

# o nome do backup é o do diretório
restaurar "$(basename "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")")" "$@"
