#!/usr/bin/env bash
# Anota o resultado de um backup para o painel. Instalado como /usr/local/bin/backup-status.sh
# e chamado pelo systemd (ExecStopPost): backup-status.sh NOME HORAS_MAXIMAS
set -euo pipefail

name=$1 max_hours=$2
dir=${STATUS_DIR:-/var/lib/backup-status}
result=${SERVICE_RESULT:-unknown}

install -d -m 755 "$dir"
ok_at=$(sed -n 's/^ok_at=//p' "$dir/$name" 2>/dev/null || true)
[ "$result" != success ] || ok_at=$(date +%s)

# grava num temporário e renomeia, para o painel nunca ler um arquivo pela metade
tmp=$(mktemp "$dir/.$name.XXXXXX")
printf 'result=%s\nok_at=%s\nmax_hours=%s\n' "$result" "$ok_at" "$max_hours" > "$tmp"
chmod 644 "$tmp"
mv "$tmp" "$dir/$name"
