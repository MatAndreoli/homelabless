# Pi-hole

Bloqueio de anúncios por DNS, escutando na interface do Tailscale (`network_mode: host`).

Painel: `http://NOME-DA-VM:8080/admin` (porta 8080 porque a 80 e a 443 já estão em uso).

## Subir

```bash
cd ~/homelabless/pihole
cp .env.example .env    # preencha a senha do painel
docker compose up -d
```

O `.env` e os dados (`etc-pihole/`) não vão para o git.

| Variável | Para que serve |
|---|---|
| `FTLCONF_dns_interface`, `FTLCONF_dns_listeningMode` | responder só na `tailscale0` |
| `FTLCONF_dns_upstreams` | DNS para onde as consultas são repassadas |
| `FTLCONF_webserver_api_password` | senha do painel |
| `FTLCONF_webserver_port` | porta do painel |
| `TZ` | fuso horário |

Para os aparelhos do tailnet usarem o Pi-hole, adicione o IP da VM (`tailscale ip -4`) como
nameserver no painel do Tailscale (DNS > Nameservers).

## Backup

Restic para o Cloudflare R2, uma vez por dia às 03:00. Guarda o export Teleporter e o `.env`;
o compose já está neste repositório. O histórico de consultas não entra.

```bash
task backup:run -- pihole          # roda agora
task backup:logs -- pihole         # log da última execução
task backup:snapshots -- pihole    # o que existe no bucket
task backup:restore -- pihole      # restaura em /tmp e valida, sem mexer no serviço
```

### Configurar em uma máquina

1. `sudo ~/homelabless/backup/install.sh pihole`
2. Preencha `/etc/restic-pihole.env` (`sudo nano`); `/root/.restic-pass` é o mesmo dos outros backups.
3. Só para repositório novo: `restic init` (seção 5 de [backup/restic-backup.md](../backup/restic-backup.md), com `/etc/restic-pihole.env`).
4. Rode o instalador de novo e teste: `sudo systemctl start pihole-backup.service`.

### Restaurar (máquina nova)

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
