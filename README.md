# homelabless

Serviços do meu homelab. Cada pasta é um projeto Docker Compose.

```bash
cd pihole
cp .env.example .env   # preencha a senha
docker compose up -d
```

Os arquivos `.env` e os dados (`etc-pihole/`) não vão para o git.

## Comandos (Task)

Instale o [Task](https://taskfile.dev) uma vez por máquina:

```bash
sh -c "$(curl -fsSL https://taskfile.dev/install.sh)" -- -b ~/.local/bin
```

Na raiz do repositório, `task` lista os comandos. Ex.: `task backup:snapshots -- pihole`.

## Backups (restic + R2)

Não usa o stow: os arquivos vão para `/etc` e `/usr/local/bin` e precisam de sudo.
Cada diretório em `backup/` é um backup, instalado separadamente.

```bash
~/homelabless/backup/install.sh                     # lista e mostra o estado
sudo ~/homelabless/backup/install.sh vw             # instala e liga (aceita vários nomes)
sudo ~/homelabless/backup/install.sh disable vw     # desliga o timer
```

O instalador diz o que falta preencher; rode de novo depois para ligar o timer.

### Máquina nova (vw)

As seções citadas são de [backup/restic-backup.md](backup/restic-backup.md).

1. Uma vez por conta: crie o bucket e um token R2 por máquina (seção 1) e o check no healthchecks.io.
2. Clone o repositório em `~/homelabless`.
3. Crie `/root/.restic-pass`. Repositório existente: use a **mesma** senha. Novo: seção 3.
   Guarde uma cópia fora do Vaultwarden.
4. `sudo ~/homelabless/backup/install.sh vw`
5. Preencha `/etc/restic-vw.env` (`sudo nano`).
6. Só para repositório novo: `restic init` (seção 5).
7. Rode o instalador de novo para ligar o timer.
8. Faça o primeiro backup e confira o log:
   `sudo systemctl start vw-backup.service` e `journalctl -u vw-backup.service -e`
9. Teste uma restauração (seção 8).

O instalador não confere se o `restic init` foi feito nem se o `VW_DATA` existe: o passo 8 confirma.
Continuam manuais: `restic check` (seção 12), repetir o teste de restauração, restaurar de
verdade (seção 11) e a segunda cópia fora do R2.

### Pi-hole

Guarda o export Teleporter e o `pihole/.env`; o compose já está neste repositório.
O histórico de consultas não entra.

1. `sudo ~/homelabless/backup/install.sh pihole`
2. Preencha `/etc/restic-pihole.env` (`sudo nano`); `/root/.restic-pass` é o mesmo dos outros backups.
3. Só para repositório novo: `restic init` (seção 5 da doc, com `/etc/restic-pihole.env`).
4. Rode o instalador de novo e teste: `sudo systemctl start pihole-backup.service`.

Para restaurar (máquina nova):

1. Clone este repositório em `~/homelabless`.
2. Crie `/root/.restic-pass` com a **mesma** senha, rode `sudo ~/homelabless/backup/install.sh pihole`
   **uma vez** e preencha `/etc/restic-pihole.env`. Não rode o instalador de novo ainda: isso ligaria
   o timer, e um Pi-hole vazio viraria o backup mais recente.
3. Baixe, valide e aplique o `.env`:

```bash
cd ~/homelabless
task backup:restore -- pihole /tmp/restaura
install -m 600 /tmp/restaura/var/backups/pihole/pihole.env pihole/.env
cp /tmp/restaura/var/backups/pihole/teleporter.zip ~/teleporter.zip
rm -rf /tmp/restaura
(cd pihole && docker compose up -d)
```

4. No painel: Settings > Teleporter > Import, com o `teleporter.zip` (se o navegador estiver em
   outro computador, copie o arquivo para lá com `scp`).
5. `docker exec pihole pihole -g` baixa as listas de novo.
6. `rm ~/teleporter.zip` e `sudo ~/homelabless/backup/install.sh pihole` (agora liga o timer).

### Restaurar e validar

`task backup:restore -- NOME [DESTINO] [SNAPSHOT]` baixa o backup e roda a validação de
`backup/NOME/restore.sh`, sem aplicar nada no serviço. Sem `DESTINO`, usa uma pasta nova em
`/tmp`; um destino com arquivos é recusado. Apague a pasta depois: ela contém segredos.

### Outras operações
Para mudar o horário, edite `backup/NOME/schedule` e rode o instalador de novo (um timer
já ligado é reiniciado). Não edite em `/etc/systemd/system`: o arquivo é gerado de novo.

Backup novo: `cp -r backup/_template backup/NOME`, troque `NOME` no
`env.example` e ajuste o `backup.sh` e o `validar()` do `restore.sh`. O horário padrão é 03:00; para mudar, crie
`backup/NOME/schedule` com o valor do `OnCalendar` (ex.: `*-*-* 03:30:00`).

Segredos ficam só em `/etc/restic-NOME.env` e `/root/.restic-pass`, nunca no repositório.
Referência completa (R2, restauração, manutenção): [backup/restic-backup.md](backup/restic-backup.md).
Testes: `bash backup/test.sh`.
