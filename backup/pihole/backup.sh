#!/usr/bin/env bash
# Backup do Pi-hole (Teleporter + .env) com restic. Configuração em /etc/restic-pihole.env.
set -euo pipefail

ENV_FILE=${ENV_FILE:-/etc/restic-pihole.env}
STAGE=${STAGE:-/var/backups/pihole}

set -a
source "$ENV_FILE"                        # RESTIC_*, AWS_*, PIHOLE_DIR, HC_URL
set +a
: "${PIHOLE_DIR:?defina PIHOLE_DIR em $ENV_FILE}"

install -d -m 700 "$STAGE"
rm -f "$STAGE/teleporter.zip" "$STAGE/pihole.env"   # nunca reenvia o de ontem

# o zip tem dados sensíveis: o diretório temporário do container sai mesmo em erro
tmp=$(docker exec pihole mktemp -d)
trap 'docker exec pihole rm -rf "$tmp"' EXIT
# o nome do zip é a última linha da saída (antes vêm avisos do FTL)
zip=$(docker exec -w "$tmp" pihole pihole-FTL --teleporter | tail -n1)
[[ $zip == *.zip ]] || { echo "Teleporter não gerou o zip" >&2; exit 1; }
docker cp "pihole:$tmp/$zip" "$STAGE/teleporter.zip"
[ -s "$STAGE/teleporter.zip" ] || { echo "zip do Teleporter vazio" >&2; exit 1; }
install -m 600 "$PIHOLE_DIR/.env" "$STAGE/pihole.env"

restic backup "$STAGE"
restic forget --keep-daily 7 --keep-weekly 4 --keep-monthly 12 --prune

# aviso de sucesso (opcional)
[ -z "${HC_URL:-}" ] || curl -fsS -m 10 "$HC_URL" >/dev/null
