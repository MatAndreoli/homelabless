# Vaultwarden

Gerenciador de senhas compatível com os apps do Bitwarden. Fica disponível só dentro do tailnet:

`https://NOME-DA-VM.SEU-TAILNET.ts.net:8443`

```
app/extensão ──► tailscale serve (:8443, HTTPS) ──► 127.0.0.1:8222 ──► container
```

O container escuta apenas em `127.0.0.1`. O HTTPS e o certificado ficam por conta do Tailscale.

## Arquivos

| Caminho | O que é | Vai para o git |
|---|---|---|
| `docker-compose.yml` | o serviço | sim |
| `.env.example` | modelo do `.env` | sim |
| `.env` | `DOMAIN`, o endereço usado pelos clientes | não |
| `vw-data/` | o cofre (`db.sqlite3`), anexos e `rsa_key.pem` | **nunca** |

## Subir

```bash
cd ~/homelabless/vw
cp .env.example .env              # ajuste o DOMAIN
mkdir -p vw-data && chmod 700 vw-data
docker compose up -d
```

A pasta `vw-data` fica em `700` para outros usuários da máquina não lerem o cofre nem a chave.

**Criar a primeira conta:** o cadastro vem desligado. Mude `SIGNUPS_ALLOWED` para `"true"` no
`docker-compose.yml`, rode `docker compose up -d`, crie a conta e volte para `"false"`.

## Tailscale

```bash
sudo tailscale serve --bg --https=8443 http://127.0.0.1:8222   # publica (sobrevive a reinício)
tailscale serve status                                         # confere
sudo tailscale serve --https=8443 off                          # tira do ar
```

- O HTTPS precisa estar habilitado no painel do Tailscale (DNS > HTTPS Certificates).
- A porta é a 8443 porque a 443 da VM já está em uso pelo Traefik.
- Desative a expiração da chave da VM (Machines > Disable key expiry), senão ela sai do tailnet.
- Não use `tailscale funnel`: ele exporia o cofre na internet.

**Nos clientes:** ligue o Tailscale e, na tela de login do app ou extensão do Bitwarden, escolha
servidor próprio (self-hosted) com o endereço acima.

## Atualizar

Faça um backup antes, troque a versão da imagem no `docker-compose.yml` e suba de novo:

```bash
task backup:run -- vw
docker compose up -d
```

## Backup

Restic para o Cloudflare R2, **a cada 3 horas** (`backup/vw/schedule`).

- **Entra:** uma cópia consistente do `db.sqlite3` e o resto do `vw-data` (anexos, `rsa_key.pem`).
- **Não entra:** `icon_cache`, `tmp` e o `.env`.
- **Retenção:** 24 snapshots por hora (uns 3 dias), 7 diários, 4 semanais e 12 mensais.
  Só o último de cada hora é mantido.

Guarde a senha do restic e as chaves do R2 **fora do Vaultwarden**: sem elas não há como restaurá-lo.

### Uso diário

Na raiz do repositório:

```bash
task backup:run -- vw          # roda agora
task backup:logs -- vw         # log da última execução
task backup:snapshots -- vw    # o que existe no bucket
task backup:restore -- vw      # restaura em /tmp e valida, sem mexer no serviço
```

Apague a pasta restaurada depois de conferir: ela contém o seu cofre.

### Configurar em uma máquina

As seções citadas são de [backup/restic-backup.md](../backup/restic-backup.md).

1. Uma vez por conta: crie o bucket e um token R2 por máquina (seção 1) e o check no healthchecks.io,
   com período de 3 horas.
2. Crie `/root/.restic-pass`. Repositório existente: use a **mesma** senha. Novo: seção 3.
3. `task backup:install -- vw` (cria `/etc/restic-vw.env` e deixa o timer desligado).
4. `sudo nano /etc/restic-vw.env`. O `VW_DATA` é o caminho absoluto de `vw/vw-data`.
5. Só para repositório novo: `restic init` (seção 5). Para recuperar um cofre existente, pule e
   siga [Restaurar de verdade](#restaurar-de-verdade) **antes** do passo 6.
6. `task backup:install -- vw` de novo, para ligar o timer.
7. `task backup:run -- vw`, `task backup:logs -- vw` e `task backup:restore -- vw`.

Se o cofre mudou de máquina, desligue o timer na antiga: dois cofres no mesmo repositório
misturam os snapshots.

### Restaurar de verdade

Substitui o cofre atual pelo do backup. Para um snapshot que não seja o último, passe o ID depois
do destino.

```bash
cd ~/homelabless
task backup:restore -- vw /tmp/restaura-vw      # só siga se aparecer "OK"
(cd vw && docker compose down)
mkdir -p vw/vw-data
sudo rm -f vw/vw-data/db.sqlite3 vw/vw-data/db.sqlite3-wal vw/vw-data/db.sqlite3-shm
sudo rsync -a /tmp/restaura-vw/var/backups/vaultwarden/files/ vw/vw-data/
sudo cp /tmp/restaura-vw/var/backups/vaultwarden/db.sqlite3 vw/vw-data/
sudo chmod 700 vw/vw-data
rm -rf /tmp/restaura-vw
(cd vw && docker compose up -d)
```
