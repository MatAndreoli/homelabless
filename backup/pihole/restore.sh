#!/usr/bin/env bash
# Restaura o backup do Pi-hole e confere o .env, o zip e o banco dentro dele.
#   sudo restore.sh [DESTINO] [SNAPSHOT]
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../_lib/restore.sh"

validar() {
  local zip env membros arquivo tmp
  env=$(achar pihole.env)
  [ -s "$env" ] || die "pihole.env vazio"
  zip=$(achar teleporter.zip)
  unzip -tq "$zip" >/dev/null || die "teleporter.zip corrompido"
  membros=$(unzip -Z1 "$zip")
  for arquivo in etc/pihole/pihole.toml etc/pihole/gravity.db; do
    grep -qxF "$arquivo" <<<"$membros" || die "falta $arquivo no teleporter.zip"
  done
  tmp=$(mktemp -d)
  unzip -p "$zip" etc/pihole/gravity.db >"$tmp/gravity.db"
  sqlite_ok "$tmp/gravity.db"
  rm -rf "$tmp"
}

restaurar pihole "$@"
