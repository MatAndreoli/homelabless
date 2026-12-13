# Homepage

Painel com o status e o link de cada serviço ([gethomepage.dev](https://gethomepage.dev)).
Pode ser instalado no celular como app (PWA).

- O ponto de status de cada cartão vem do Docker (container rodando e saudável). Ele não testa o link.
- Os números vêm dos widgets do Pi-hole, Dockhand e Beszel.
- Os cartões de backup mostram o resultado da última execução de cada timer.
- O topo tem data e clima (o navegador pede a localização na primeira vez) e há links de administração.

## Subir

Suba antes o `beszel` e o `dockhand`: o Homepage entra nas redes Docker deles.
O widget do Pi-hole usa o endereço do [Tailscale Service](../tailscale-services.md) `pihole`,
porque o firewall da VM não deixa containers acessarem a porta 8080 da máquina.

```bash
cp .env.example .env && chmod 600 .env   # preencha TAILNET e as credenciais
docker compose up -d
```

Depois de mudar o `.env`, rode `docker compose up -d` de novo.

## Credenciais dos widgets

| Widget | O que colocar no `.env` |
|---|---|
| Pi-hole | `PIHOLE_KEY`: uma *app password* (Settings > Web interface / API, modo Expert) |
| Dockhand | `DOCKHAND_USER` e `DOCKHAND_PASSWORD`: usuário local, sem 2FA |
| Beszel | `BESZEL_USER`, `BESZEL_PASSWORD`: superusuário; `BESZEL_SYSTEM`: nome do sistema |

Sem as credenciais, o cartão continua com link e status, e o widget mostra erro.

## Status dos backups

Instale ou reinstale os backups para o systemd passar a anotar o resultado:

```bash
sudo ~/homelabless/backup/install.sh vw pihole
```

O resultado vai para `/var/lib/backup-status/NOME` e o container `backup-status` o entrega ao painel:

| Estado | Significado |
|---|---|
| ✅ OK | a última execução deu certo |
| ❌ Falhou | a última execução terminou com erro (`task backup:logs -- NOME`) |
| ⚠️ Atrasado | sem sucesso há mais que o limite (`backup/NOME/max-hours`, padrão 26) |
| Sem dados | nenhuma execução anotada ainda |

Só contam execuções pelo systemd (timer ou `task backup:run`), não o script chamado à mão.
Backup novo: acrescente um cartão em `config/services.yaml` trocando o `job=`.

## Acesso

Crie o Service `homepage` seguindo [tailscale-services.md](../tailscale-services.md) e rode na VM:

```bash
sudo tailscale serve --service=svc:homepage --https=443 127.0.0.1:3000
```

No celular, com o Tailscale ligado, abra `https://homepage.SEU-TAILNET.ts.net`:

- Android (Chrome): menu > **Instalar app**
- iPhone (Safari): compartilhar > **Adicionar à Tela de Início**

## Segurança

O `dockerproxy` só permite leitura, mas a leitura inclui a configuração dos containers
(variáveis de ambiente inclusive). Não publique a porta dele.

## Alterar

Os arquivos ficam em `config/`: `services.yaml` (cartões), `settings.yaml` (visual),
`widgets.yaml` (topo), `bookmarks.yaml` (links). Não há backup: tudo está no git, menos o `.env`.
