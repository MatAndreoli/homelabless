# homelabless

Serviços do meu homelab. Cada pasta é um projeto Docker Compose.

| Serviço | O que é | Documentação |
|---|---|---|
| Pi-hole | bloqueio de anúncios por DNS | [pihole/README.md](pihole/README.md) |
| Vaultwarden | gerenciador de senhas | [vw/README.md](vw/README.md) |
| Dockhand | interface web do Docker | [dockhand/README.md](dockhand/README.md) |
| Beszel | monitoramento da VM e dos containers | [beszel/README.md](beszel/README.md) |
| Homepage | painel com o status e os links dos serviços | [homepage/README.md](homepage/README.md) |
| Nokori | controle financeiro (app e PostgreSQL) | [nokori/README.md](nokori/README.md) |

Cada README explica como subir e acessar o serviço e, quando há backup, como fazer e restaurar.
Os arquivos `.env` e os dados não vão para o git.

Para acessar os serviços por nome, sem porta, veja [tailscale-services.md](tailscale-services.md).

## Comandos (Task)

Instale o [Task](https://taskfile.dev) uma vez por máquina:

```bash
sh -c "$(curl -fsSL https://taskfile.dev/install.sh)" -- -b ~/.local/bin
```

Na raiz do repositório, `task` lista os comandos. Ex.: `task backup:snapshots -- pihole`.

### Serviços

```bash
task docker:ps                    # todos
task docker:up -- homepage        # sobe ou aplica mudanças no compose e no .env
task docker:logs -- vw
task docker:update -- dockhand    # baixa a imagem da versão do compose e recria
```

Há também `docker:down` e `docker:restart`. O nome é o da pasta. Só `ps` e `up` aceitam rodar sem
nome (todos), para ninguém derrubar o Pi-hole, que é o DNS do tailnet, sem querer.
Onde a versão é fixa no `docker-compose.yml`, atualizar exige mudar a versão antes.

## Backups (restic + R2)

Não usa o stow: os arquivos vão para `/etc` e `/usr/local/bin` e precisam de sudo.
Cada diretório em `backup/` é um backup, instalado separadamente.

```bash
~/homelabless/backup/install.sh                     # lista e mostra o estado
sudo ~/homelabless/backup/install.sh vw             # instala e liga (aceita vários nomes)
sudo ~/homelabless/backup/install.sh disable vw     # desliga o timer
```

O instalador diz o que falta preencher; rode de novo depois para ligar o timer.

### Restaurar e validar

`task backup:restore -- NOME [DESTINO] [SNAPSHOT]` baixa o backup e roda a validação de
`backup/NOME/restore.sh`, sem aplicar nada no serviço. Sem `DESTINO`, usa uma pasta nova em
`/tmp`; um destino com arquivos é recusado. Apague a pasta depois: ela contém segredos.

### Outras operações
Para mudar o horário, edite `backup/NOME/schedule` e rode o instalador de novo (um timer
já ligado é reiniciado). Não edite em `/etc/systemd/system`: o arquivo é gerado de novo.

Backup novo: `cp -r backup/_template backup/NOME`, troque `NOME` no
`env.example` e ajuste o `backup.sh` e o `validar()` do `restore.sh`. O horário padrão é 03:00; para mudar, crie
`backup/NOME/schedule` com o valor do `OnCalendar` (ex.: `*-*-* 03:30:00`). O `vw` roda a cada 3 horas
e guarda também os últimos 24 snapshots por hora (`--keep-hourly 24`).

Cada execução é anotada em `/var/lib/backup-status/` e aparece no [Homepage](homepage/README.md).

Segredos ficam só em `/etc/restic-NOME.env` e `/root/.restic-pass`, nunca no repositório.
Referência completa (R2, restauração, manutenção): [backup/restic-backup.md](backup/restic-backup.md).
Testes: `bash backup/test.sh`.
