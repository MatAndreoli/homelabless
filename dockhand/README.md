# Dockhand

Interface web para o Docker. Fica disponível só dentro do tailnet:

`https://NOME-DA-VM.SEU-TAILNET.ts.net:8444`

O container escuta em `127.0.0.1:8300`. O login é o do próprio Dockhand.

> O Dockhand usa o socket do Docker: quem entra nele controla a máquina inteira.
> Mantenha a autenticação ligada e não use `tailscale funnel`.

## Subir

```bash
cd ~/homelabless/dockhand
docker compose up -d
sudo tailscale serve --bg --https=8444 http://127.0.0.1:8300
```

Os dados (`data/`, com banco e chave de criptografia) não vão para o git e não têm backup.
