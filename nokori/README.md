# Nokori

Controle financeiro pessoal. Roda como o app (imagem `matandreoli/nokori`) e um PostgreSQL 18, no mesmo compose. O app só responde no tailnet, pelo Tailscale Service `svc:nokori`.

```
app/ ──► tailscale serve (svc:nokori, :443) ──► 127.0.0.1:8400 ──► nokori ──► nokori-db (rede interna `dados`)
```

## Arquivos

| Caminho | O que é | Vai para o git |
|---|---|---|
| `docker-compose.yml` | app e PostgreSQL | sim |
| `.env.example` | modelo do `.env` | sim |
| `.env` | senha do banco e login autorizado | não |
| volume `nokori_db` | os dados (Docker) | **nunca** |

A imagem é arm64, como a VM. O banco não tem porta publicada: só o app o alcança, pela rede `dados`, que não tem saída para fora.

## Subir

```bash
cd ~/homelabless/nokori
cp .env.example .env
# edite: NOKORI_DB_PASSWORD (openssl rand -hex 24) e NOKORI_OWNER_LOGIN (seu login do Tailscale)
cd ~/homelabless && task docker:up -- nokori
curl -s http://127.0.0.1:8400/api/health    # {"ok":true}
```

As migrations rodam quando o app sobe. Se uma falhar, o app não sobe: `task docker:logs -- nokori` mostra o motivo.

## Tailscale

```bash
sudo tailscale serve --service=svc:nokori --https=443 127.0.0.1:8400
```

A definição do Service e a regra de acesso já estão no painel (seção 4 de [tailscale-services.md](../tailscale-services.md)). Aprove o host pendente e teste `https://nokori.SEU-TAILNET.ts.net` a partir de outro aparelho.

- Não use `tailscale funnel`: ele exporia o app e os dados na internet.
- A porta 8400 fica só em 127.0.0.1: quem a alcança pode forjar o cabeçalho de identidade.

## Login autorizado

`NOKORI_OWNER_LOGIN` precisa ser igual ao login do Tailscale que acessa o app. Se o login mudar (outra conta ou outro e-mail), troque no `.env` e aplique:

```bash
task docker:up -- nokori
```

Sem isso, o app passa a recusar o acesso.

## Atualizar

Faça um backup antes, troque a tag da imagem em `docker-compose.yml` e suba de novo:

```bash
task backup:run -- nokori
# em nokori/docker-compose.yml: image: matandreoli/nokori:NOVA_VERSAO
task docker:up -- nokori
```

## Backup

`pg_dump` no formato do `pg_restore`, a cada 3 horas (`backup/nokori/schedule`), enviado com restic para o Cloudflare R2. Retenção: 24 horários, 7 diários, 4 semanais e 12 mensais. O resultado aparece no [Homepage](../homepage/README.md).

Configurar em uma máquina:

1. `task backup:install -- nokori` (cria `/etc/restic-nokori.env` e deixa o timer desligado).
2. Preencha `/etc/restic-nokori.env` com o bucket e o token R2. A senha do restic é a mesma de `/root/.restic-pass`.
3. Uma vez: `sudo bash -c 'set -a; source /etc/restic-nokori.env; set +a; restic init'`.
4. `task backup:install -- nokori` de novo, para ligar o timer.
5. `task backup:run -- nokori`, `task backup:logs -- nokori` e `task backup:snapshots -- nokori` para conferir.

## Restaurar

Valida sem mexer no banco:

```bash
task backup:restore -- nokori /tmp/restaura-nokori
```

Só siga se aparecer `OK`. A validação sobe um PostgreSQL 18 temporário, restaura o dump, confere as migrations e descarta o contêiner.

Aplicar no banco real é manual e **substitui** o que houver nele:

```bash
cd ~/homelabless/nokori
docker compose stop app
docker exec -i nokori-db pg_restore -U nokori -d nokori --clean --if-exists --no-owner \
  --single-transaction --exit-on-error \
  < /tmp/restaura-nokori/var/backups/nokori/nokori.dump
docker compose up -d app
curl -s http://127.0.0.1:8400/api/health
rm -rf /tmp/restaura-nokori
```

## Recriar o banco do zero

Apaga todos os dados. Faça um backup antes.

```bash
task backup:run -- nokori
cd ~/homelabless/nokori
docker compose down
docker volume rm nokori_db
cd ~/homelabless && task docker:up -- nokori
```
