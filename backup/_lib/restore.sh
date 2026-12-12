# Parte comum dos restore.sh. Cada backup define validar() e chama: restaurar NOME "$@"
#   sudo backup/NOME/restore.sh [DESTINO] [SNAPSHOT]
# Só baixa e valida os arquivos; não aplica nada no serviço.

die() { echo "$*" >&2; exit 1; }

# achar <arquivo>: caminho do arquivo restaurado, ou erro
achar() {
  local f
  f=$(find "$destino" -type f -name "$1" -print -quit)
  [ -n "$f" ] || die "$1 não veio no backup"
  echo "$f"
}

# sqlite_ok <arquivo>: integridade de um banco SQLite
sqlite_ok() {
  local r
  r=$(sqlite3 "$1" "PRAGMA integrity_check;") || r=erro
  [ "$r" = ok ] || die "$(basename "$1") corrompido: $r"
}

restaurar() {
  local nome=$1 snapshot=${3:-latest}
  local env_file=${ENV_FILE:-/etc/restic-$1.env}
  destino=${2:-}

  [ -r "$env_file" ] || die "não consigo ler $env_file (rode com sudo)"
  set -a
  source "$env_file"
  set +a

  if [ -z "$destino" ]; then
    destino=$(mktemp -d "${TMPDIR:-/tmp}/restore-$nome.XXXXXX")
  else
    mkdir -p "$destino"
    # arquivos antigos seriam sobrescritos, ou validados no lugar dos restaurados
    [ -z "$(ls -A "$destino")" ] || die "destino $destino não está vazio"
  fi
  chmod 700 "$destino"
  # com sudo, devolve os arquivos ao usuário, mesmo se a validação falhar
  [ -z "${SUDO_USER:-}" ] || trap 'chown -R "$SUDO_USER:" "$destino"' EXIT

  restic restore "$snapshot" --target "$destino" || die "restic restore falhou"
  [ -n "$(find "$destino" -type f -print -quit)" ] || die "nenhum arquivo restaurado"
  validar
  echo "OK: backup restaurado e validado em $destino"
}
