# Beszel

Monitoramento da VM e dos containers. Fica disponível só dentro do tailnet:

`https://NOME-DA-VM.SEU-TAILNET.ts.net:8445`

O hub escuta em `127.0.0.1:8090`. O agent fala com ele pela rede do compose.

## Subir

```bash
cd ~/homelabless/beszel
cp .env.example .env    # APP_URL, chave e token do agent
docker compose up -d
sudo tailscale serve --bg --https=8445 http://127.0.0.1:8090
```

Em uma instalação nova, suba primeiro só o hub (`docker compose up -d beszel-hub`, com valores
quaisquer no `.env`), crie o usuário, clique em "Add System", copie chave e token para o `.env`
e suba o resto.

Os dados (`hub-data/`, `agent-data/`, `socket/`) e o `.env` não vão para o git e não têm backup.
