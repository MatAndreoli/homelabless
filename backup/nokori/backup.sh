#!/usr/bin/env bash
# Backup do Nokori: pg_dump do PostgreSQL do compose em nokori/, enviado com restic.
# Configuração em /etc/restic-nokori.env.
set -euo pipefail

ENV_FILE=${ENV_FILE:-/etc/restic-nokori.env}
STAGE=${STAGE:-/var/backups/nokori}

set -a
source "$ENV_FILE"                        # RESTIC_*, AWS_*, HC_URL
set +a
DB=${NOKORI_DB_CONTAINER:-nokori-db}

install -d -m 700 "$STAGE"
# formato custom (-Fc) para o pg_restore; usuário e banco vêm do próprio container
docker exec "$DB" sh -c 'pg_dump -U "$POSTGRES_USER" -Fc "$POSTGRES_DB"' > "$STAGE/nokori.dump.tmp"
[ -s "$STAGE/nokori.dump.tmp" ] || { echo "pg_dump vazio" >&2; exit 1; }
mv "$STAGE/nokori.dump.tmp" "$STAGE/nokori.dump"

restic backup "$STAGE"
restic forget --keep-hourly 24 --keep-daily 7 --keep-weekly 4 --keep-monthly 12 --prune

# aviso de sucesso (opcional)
[ -z "${HC_URL:-}" ] || curl -fsS -m 10 "$HC_URL" >/dev/null
