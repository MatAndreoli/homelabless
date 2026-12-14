#!/usr/bin/env bash
# Testes do install.sh e dos scripts de backup: cópia de backup/, raiz falsa (DESTDIR)
# e comandos externos simulados no PATH. Não usa sudo nem toca no sistema.
# Uso: bash backup/test.sh
set -euo pipefail

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
ORIG="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="$TMP/backup" STUBS="$TMP/bin" LOG="$TMP/log" OUT="$TMP/out"
export LOG
mkdir -p "$STUBS"

for c in systemctl apt-get pacman restic sqlite3 rsync curl docker unzip; do
  cat > "$STUBS/$c" <<'EOF'
#!/bin/sh
name=$(basename "$0")
echo "$name $*" >> "$LOG"
case "$name $*" in
  "systemctl is-enabled"*) for last; do :; done; [ -f "$LOG.enabled-$last" ]; exit ;;
  "docker exec"*"mktemp -d") echo /tmp/x ;;
  "docker exec"*"pg_dump"*) printf "%s" "${DUMP-dump-falso}" ;;
  "docker exec"*"psql"*) echo "${PSQL-1}" ;;
  "docker exec"*"--teleporter") echo "${TELEPORTER-pi-hole.zip}" ;;
  "docker cp"*) for last; do :; done; echo zip > "$last" ;;
  "restic restore"*) for last; do :; done; mkdir -p "$last/var/backups/x"
    for f in ${RESTORED-db.sqlite3 teleporter.zip pihole.env}; do echo dado > "$last/var/backups/x/$f"; done ;;
  "sqlite3 "*integrity_check*) echo "${INTEGRITY-ok}" ;;
  "unzip -Z1"*) printf '%s\n' ${ZIP_LIST-etc/pihole/pihole.toml etc/pihole/gravity.db} ;;
esac
[ -z "${FAIL_MATCH:-}" ] || case "$name $*" in *"$FAIL_MATCH"*) exit 1 ;; esac
EOF
  chmod +x "$STUBS/$c"
done

fail() { echo "FALHOU: $*"; echo "--- saída"; cat "$OUT" 2>/dev/null; echo "--- chamadas"; cat "$LOG" 2>/dev/null; exit 1; }
has() { grep -qF -- "$2" "$1" || fail "esperava '$2' em $1"; }
hasnt() { ! grep -qF -- "$2" "$1" || fail "não esperava '$2' em $1"; }
mode() { [ "$(stat -c %a "$1")" = "$2" ] || fail "modo de $1 deveria ser $2"; }

# cenário limpo: cópia nova de backup/ e raiz falsa vazia
reset() {
  rm -rf "$SRC" "$TMP/root" "$LOG"*
  cp -r "$ORIG" "$SRC"
  R="$TMP/root"; mkdir -p "$R/root"; : > "$LOG"
}
run() { PATH="$STUBS:$PATH" DESTDIR="$R" SKIP_DEPS="${SKIP_DEPS-1}" bash "$SRC/install.sh" "$@" > "$OUT" 2>&1; }
# preenche o env de um backup com valores falsos, com as chaves do modelo
fill() {
  mkdir -p "$R/etc"
  sed -e 's/SEU_ACCOUNT_ID/conta/; s/COLE_AQUI/falso/; s#/CAMINHO/.*#/dados#; s/NOME$/x/' \
    "$SRC/$1/env.example" > "$R/etc/restic-$1.env"
}
password() { echo senha-falsa > "$R/root/.restic-pass"; }
second_job() { cp -r "$SRC/_template" "$SRC/outro"; }

echo "== lista e estados"
reset; second_job
run; has "$OUT" "vw                   não instalado"; has "$OUT" "outro"; hasnt "$OUT" "_template"
run vw; run; has "$OUT" "vw                   instalado, desligado"
: > "$LOG.enabled-vw-backup.timer"
run; has "$OUT" "vw                   ativo"

echo "== argumentos inválidos não instalam nada"
reset
for bad in nada _template ../vw "vw nada"; do
  run $bad && fail "aceitou '$bad'"
  has "$OUT" "backup desconhecido"
  [ ! -e "$R/etc" ] || fail "'$bad' criou arquivos"
done
run disable && fail "disable sem nome passou"
has "$OUT" "informe ao menos um nome"
if [ "$(id -u)" != 0 ]; then
  PATH="$STUBS:$PATH" bash "$SRC/install.sh" vw > "$OUT" 2>&1 && fail "instalou sem root"
  has "$OUT" "rode com sudo"
fi

echo "== primeira instalação deixa o timer desligado"
reset; run vw
has "$OUT" "timer ainda desligado"
hasnt "$LOG" "systemctl enable"
cmp "$SRC/vw/env.example" "$R/etc/restic-vw.env" || fail "env difere do modelo"
cmp "$SRC/vw/backup.sh" "$R/usr/local/bin/vw-backup.sh" || fail "script difere"
mode "$R/etc/restic-vw.env" 600
mode "$R/usr/local/bin/vw-backup.sh" 700
has "$R/etc/systemd/system/vw-backup.service" "ExecStart=/usr/local/bin/vw-backup.sh"
has "$R/etc/systemd/system/vw-backup.timer" "OnCalendar=*-*-* 00/3:00:00"
has "$R/etc/systemd/system/vw-backup.timer" "Persistent=true"
# sem NOME/schedule vale o padrão diário
run pihole; has "$R/etc/systemd/system/pihole-backup.timer" "OnCalendar=*-*-* 03:00:00"

echo "== só liga com env preenchido e senha"
reset; fill vw; run vw
hasnt "$LOG" "systemctl enable"
reset; password; run vw
hasnt "$LOG" "systemctl enable"
reset; fill vw; password; run vw
has "$LOG" "systemctl enable --now vw-backup.timer"
has "$OUT" "timer ligado"

echo "== rodar de novo preserva o env e não cria cópia do script"
env_antes=$(cat "$R/etc/restic-vw.env")
run vw
[ "$(cat "$R/etc/restic-vw.env")" = "$env_antes" ] || fail "env foi alterado"
! compgen -G "$R/usr/local/bin/*.bak-*" > /dev/null || fail "criou cópia sem necessidade"

echo "== script alterado ganha cópia antes de ser trocado"
echo "# antigo" > "$R/usr/local/bin/vw-backup.sh"
run vw
has "$(compgen -G "$R/usr/local/bin/vw-backup.sh.bak-*")" "# antigo"
cmp "$SRC/vw/backup.sh" "$R/usr/local/bin/vw-backup.sh" || fail "script não foi trocado"

echo "== novo horário vai para o timer e reinicia só o que já estava ligado"
: > "$LOG"; echo '*-*-* 04:30:00' > "$SRC/vw/schedule"
run vw
has "$R/etc/systemd/system/vw-backup.timer" "OnCalendar=*-*-* 04:30:00"
has "$LOG" "systemctl daemon-reload"
has "$LOG" "systemctl try-restart vw-backup.timer"

echo "== env sem variável do modelo: mantém o script antigo e segue com os outros"
reset; second_job; fill vw; sed -i '/^VW_DATA=/d' "$R/etc/restic-vw.env"
mkdir -p "$R/usr/local/bin"; echo "# em uso" > "$R/usr/local/bin/vw-backup.sh"
run vw outro && fail "deveria sair com erro"
has "$OUT" "adicione VW_DATA"
has "$R/usr/local/bin/vw-backup.sh" "# em uso"
[ -x "$R/usr/local/bin/outro-backup.sh" ] || fail "o segundo backup não foi instalado"

echo "== disable desliga só o escolhido"
reset; second_job; run disable vw
has "$LOG" "systemctl disable --now vw-backup.timer"
hasnt "$LOG" "outro-backup.timer"

echo "== dependências"
reset; SKIP_DEPS=0 run vw
has "$LOG" "apt-get install -y restic sqlite3 rsync curl unzip"

# ---- scripts de backup ----
# job <script> <linhas do env...>: roda o script com um env falso
job() {
  local script=$1; shift
  : > "$LOG"; printf '%s\n' "$@" > "$TMP/env"
  PATH="$STUBS:$PATH" ENV_FILE="$TMP/env" STAGE="$TMP/stage" bash "$script" > "$OUT" 2>&1
}
FORGET="restic forget --keep-daily 7 --keep-weekly 4 --keep-monthly 12 --prune"

echo "== vw/backup.sh"
reset
job "$SRC/vw/backup.sh" VW_DATA=/dados HC_URL=https://exemplo.invalid/ping || fail "vw falhou"
has "$LOG" "sqlite3 /dados/db.sqlite3 .backup '$TMP/stage/db.sqlite3'"
has "$LOG" "rsync -a --delete --exclude db.sqlite3* --exclude icon_cache --exclude tmp /dados/ $TMP/stage/files/"
has "$LOG" "restic backup $TMP/stage"
# a cada 3h: sem keep-hourly só sobraria o último snapshot de cada dia
has "$LOG" "restic forget --keep-hourly 24 --keep-daily 7 --keep-weekly 4 --keep-monthly 12 --prune"
has "$LOG" "curl -fsS -m 10 https://exemplo.invalid/ping"
mode "$TMP/stage" 700
job "$SRC/vw/backup.sh" VW_DATA=/dados HC_URL= || fail "vw sem HC_URL falhou"
hasnt "$LOG" "curl"
FAIL_MATCH="restic backup" job "$SRC/vw/backup.sh" VW_DATA=/dados HC_URL=https://exemplo.invalid/ping \
  && fail "ignorou erro do restic"
hasnt "$LOG" "restic forget"; hasnt "$LOG" "curl"
job "$SRC/vw/backup.sh" HC_URL= && fail "rodou sem VW_DATA"
has "$OUT" "defina VW_DATA"; hasnt "$LOG" "restic"

echo "== _template/backup.sh"
job "$SRC/_template/backup.sh" SOURCE=/dados HC_URL= || fail "modelo falhou"
has "$LOG" "restic backup /dados --exclude-caches --exclude *.tmp"
has "$LOG" "$FORGET"; hasnt "$LOG" "curl"
job "$SRC/_template/backup.sh" HC_URL= && fail "rodou sem SOURCE"
has "$OUT" "defina SOURCE"
# sem ENV_FILE, o nome do env vem do nome do script instalado
cp "$SRC/_template/backup.sh" "$TMP/zz-teste-backup.sh"
PATH="$STUBS:$PATH" bash "$TMP/zz-teste-backup.sh" > "$OUT" 2>&1 && fail "rodou sem env"
has "$OUT" "/etc/restic-zz-teste.env"

echo "== pihole/backup.sh"
reset; rm -rf "$TMP/stage" "$TMP/ph"; mkdir -p "$TMP/ph"; echo "SENHA=falsa" > "$TMP/ph/.env"
P="$SRC/pihole/backup.sh"
job "$P" PIHOLE_DIR="$TMP/ph" HC_URL=https://exemplo.invalid/ping || fail "pihole falhou"
has "$LOG" "docker exec -w /tmp/x pihole pihole-FTL --teleporter"
has "$LOG" "docker cp pihole:/tmp/x/pi-hole.zip $TMP/stage/teleporter.zip"
has "$LOG" "docker exec pihole rm -rf /tmp/x"
has "$LOG" "restic backup $TMP/stage"
has "$LOG" "$FORGET"
has "$LOG" "curl -fsS -m 10 https://exemplo.invalid/ping"
cmp "$TMP/ph/.env" "$TMP/stage/pihole.env" || fail ".env não foi copiado"
mode "$TMP/stage" 700; mode "$TMP/stage/pihole.env" 600
hasnt "$OUT" "falsa"
# falhas: nada é enviado e o diretório temporário do container é removido
nada() { hasnt "$LOG" "restic"; hasnt "$LOG" "curl"; }
limpa() { has "$LOG" "docker exec pihole rm -rf /tmp/x"; }
for saida in "" "erro qualquer"; do
  TELEPORTER="$saida" job "$P" PIHOLE_DIR="$TMP/ph" HC_URL=x && fail "aceitou saída '$saida'"; nada; limpa
done
FAIL_MATCH="--teleporter" job "$P" PIHOLE_DIR="$TMP/ph" HC_URL=x && fail "ignorou erro do Teleporter"; nada; limpa
FAIL_MATCH="mktemp" job "$P" PIHOLE_DIR="$TMP/ph" HC_URL=x && fail "ignorou container parado"; nada
FAIL_MATCH="docker cp" job "$P" PIHOLE_DIR="$TMP/ph" HC_URL=x && fail "ignorou erro na cópia"; nada; limpa
rm "$TMP/ph/.env"
job "$P" PIHOLE_DIR="$TMP/ph" HC_URL=x && fail "rodou sem .env"; nada
job "$P" HC_URL= && fail "rodou sem PIHOLE_DIR"; has "$OUT" "defina PIHOLE_DIR"; nada

echo "== registro do resultado para o painel"
reset; fill vw; password; run vw; run pihole
has "$R/etc/systemd/system/vw-backup.service" "ExecStopPost=/usr/local/bin/backup-status.sh vw 4"
has "$R/etc/systemd/system/pihole-backup.service" "ExecStopPost=/usr/local/bin/backup-status.sh pihole 26"
cmp "$SRC/_lib/status.sh" "$R/usr/local/bin/backup-status.sh" || fail "status.sh difere"
mode "$R/usr/local/bin/backup-status.sh" 700
S="$TMP/status"; rm -rf "$S"
registra() { STATUS_DIR="$S" SERVICE_RESULT="$1" bash "$SRC/_lib/status.sh" vw 4; }
# cgi: resposta que o painel lê
cgi() { STATUS_DIR="$S" QUERY_STRING="$1" sh "$ORIG/../homepage/status/backup" > "$OUT" 2>&1; }
cgi job=vw; has "$OUT" '"estado":"Sem dados"'
registra success; mode "$S" 755; mode "$S/vw" 644
cgi job=vw; has "$OUT" '"estado":"✅ OK"'; has "$OUT" '"ultimo_ok":"2'
antes=$(grep '^ok_at=' "$S/vw")
registra exit-code
[ "$(grep '^ok_at=' "$S/vw")" = "$antes" ] || fail "falha apagou o último sucesso"
cgi job=vw; has "$OUT" '"estado":"❌ Falhou"'; has "$OUT" '"ultimo_ok":"2'
printf 'result=success\nok_at=%s\nmax_hours=4\n' "$(($(date +%s) - 5 * 3600))" > "$S/vw"
cgi job=vw; has "$OUT" '"estado":"⚠️ Atrasado"'
cgi job=../etc/passwd; has "$OUT" "Status: 400"
rm -rf "$S"; registra exit-code; cgi job=vw
has "$OUT" '"estado":"❌ Falhou"'; has "$OUT" '"ultimo_ok":null'

echo "== restore.sh"
# rest <nome> [destino] [snapshot]
rest() {
  local name=$1; shift
  : > "$LOG"; echo "RESTIC_REPOSITORY=falso" > "$TMP/env"
  SUDO_USER= TMPDIR="$TMP" PATH="$STUBS:$PATH" ENV_FILE="$TMP/env" bash "$SRC/$name/restore.sh" "$@" > "$OUT" 2>&1
}
reset; second_job
for n in vw pihole outro; do
  rm -rf "$TMP/dest"
  rest $n "$TMP/dest" || fail "restore $n falhou"
  has "$LOG" "restic restore latest --target $TMP/dest"
  has "$OUT" "OK: backup restaurado e validado em $TMP/dest"
  mode "$TMP/dest" 700
done
rest vw || fail "restore sem destino falhou"
has "$LOG" "restic restore latest --target $TMP/restore-vw."
rm -rf "$TMP/dest"; rest vw "$TMP/dest" abc123 || fail "restore de snapshot falhou"
has "$LOG" "restic restore abc123 --target"
# destino com arquivos: não sobrescreve
rest vw "$TMP/dest" && fail "aceitou destino com arquivos"
has "$OUT" "não está vazio"; hasnt "$LOG" "restic"
# ruim <nome> <mensagem>: restaura num destino limpo e espera falha na validação
ruim() {
  rm -rf "$TMP/dest"
  rest "$1" "$TMP/dest" && fail "$1: validação deveria falhar ($2)"
  has "$OUT" "$2"; hasnt "$OUT" "OK:"
}
INTEGRITY="row 1 missing" ruim vw "db.sqlite3 corrompido"
RESTORED=outro ruim vw "db.sqlite3 não veio no backup"
RESTORED=teleporter.zip ruim pihole "pihole.env não veio no backup"
RESTORED=pihole.env ruim pihole "teleporter.zip não veio no backup"
ZIP_LIST=etc/hosts ruim pihole "falta etc/pihole/pihole.toml"
INTEGRITY=erro ruim pihole "gravity.db corrompido"
RESTORED= ruim outro "nenhum arquivo restaurado"
FAIL_MATCH="unzip -tq" ruim pihole "teleporter.zip corrompido"
FAIL_MATCH="restic restore" ruim vw "restic restore falhou"

echo "== nokori/backup.sh"
reset
N="$SRC/nokori/backup.sh"
job "$N" HC_URL=https://exemplo.invalid/ping || fail "nokori falhou"
has "$LOG" "docker exec nokori-db sh -c"
has "$LOG" "pg_dump -U"
[ -s "$TMP/stage/nokori.dump" ] || fail "dump não foi gravado"
[ ! -e "$TMP/stage/nokori.dump.tmp" ] || fail "sobrou arquivo temporário"
has "$LOG" "restic backup $TMP/stage"
has "$LOG" "restic forget --keep-hourly 24 --keep-daily 7 --keep-weekly 4 --keep-monthly 12 --prune"
has "$LOG" "curl -fsS -m 10 https://exemplo.invalid/ping"
mode "$TMP/stage" 700
rm -rf "$TMP/stage"
DUMP= job "$N" HC_URL=https://exemplo.invalid/ping && fail "aceitou dump vazio"
hasnt "$LOG" "restic"; hasnt "$LOG" "curl"
[ ! -e "$TMP/stage/nokori.dump" ] || fail "dump vazio foi promovido"
rm -rf "$TMP/stage"
FAIL_MATCH="pg_dump" job "$N" HC_URL=x && fail "ignorou erro do pg_dump"
hasnt "$LOG" "restic"
FAIL_MATCH="restic backup" job "$N" HC_URL=https://exemplo.invalid/ping && fail "ignorou erro do restic"
hasnt "$LOG" "restic forget"; hasnt "$LOG" "curl"
job "$N" HC_URL= || fail "nokori sem HC_URL falhou"
hasnt "$LOG" "curl"

echo "== nokori/restore.sh"
reset
rm -rf "$TMP/dest"
RESTORED=nokori.dump rest nokori "$TMP/dest" || fail "restore nokori falhou"
has "$OUT" "OK: backup restaurado e validado em $TMP/dest"
has "$LOG" "docker run -d --rm --name nokori-restore-"
has "$LOG" "pg_restore"
has "$LOG" "docker rm -f nokori-restore-"
rm -rf "$TMP/dest"
RESTORED=outro ruim nokori "nokori.dump não veio no backup"
rm -rf "$TMP/dest"
PSQL=0 RESTORED=nokori.dump rest nokori "$TMP/dest" && fail "aceitou dump sem migrations"
has "$OUT" "nokori.dump não passou na validação"; hasnt "$OUT" "OK:"
has "$LOG" "docker rm -f nokori-restore-"
rm -rf "$TMP/dest"
FAIL_MATCH="pg_restore" RESTORED=nokori.dump rest nokori "$TMP/dest" && fail "ignorou erro do pg_restore"
has "$LOG" "docker rm -f nokori-restore-"
rm -rf "$TMP/dest"
FAIL_MATCH="docker run" RESTORED=nokori.dump rest nokori "$TMP/dest" && fail "ignorou falha ao subir o PostgreSQL"
rm -rf "$TMP/dest"

echo "OK: todos os testes passaram"
