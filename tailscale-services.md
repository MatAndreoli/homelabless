# Tailscale Services

Dá a cada serviço um nome próprio no tailnet, no lugar de `NOME-DA-VM:porta`.
Troque `NOME-DA-VM` e `SEU-TAILNET` pelos seus valores.

| Serviço | Endereço com porta | Endereço com Service | Destino na VM |
|---|---|---|---|
| Vaultwarden | `https://NOME-DA-VM.SEU-TAILNET.ts.net:8443` | `https://vault.SEU-TAILNET.ts.net` | `127.0.0.1:8222` |
| Dockhand | `https://NOME-DA-VM.SEU-TAILNET.ts.net:8444` | `https://dockhand.SEU-TAILNET.ts.net` | `127.0.0.1:8300` |
| Beszel | `https://NOME-DA-VM.SEU-TAILNET.ts.net:8445` | `https://beszel.SEU-TAILNET.ts.net` | `127.0.0.1:8090` |
| Pi-hole (painel) | `http://NOME-DA-VM:8080/admin` | `https://pihole.SEU-TAILNET.ts.net/admin` | `127.0.0.1:8080` |
| Homepage | — | `https://homepage.SEU-TAILNET.ts.net` | `127.0.0.1:3000` |
| Nokori | — | `https://nokori.SEU-TAILNET.ts.net` | `127.0.0.1:8400` |

## Requisitos

- Tailscale 1.86.0 ou mais novo na VM.
- HTTPS habilitado no painel (DNS > HTTPS Certificates).
- A VM que hospeda os Services precisa ter uma **tag**.
- Clientes Linux com Tailscale 1.93 ou anterior: `sudo tailscale set --accept-routes`.

## 1. Política de acesso (antes de pôr a tag)

Ao receber uma tag, a máquina deixa de pertencer ao seu usuário. A regra padrão do Tailscale SSH
(`autogroup:self`) para de valer para ela, então ajuste a política **antes**, em
[Access controls](https://console.tailscale.com/admin/acls), juntando com o que já existe:

```json
"tagOwners": {
  "tag:server": ["autogroup:admin"]
},
"grants": [
  { "src": ["autogroup:member"], "dst": ["tag:server"], "ip": ["*"] },
  { "src": ["autogroup:member"], "dst": ["svc:vault", "svc:dockhand", "svc:beszel", "svc:pihole", "svc:homepage", "svc:nokori"], "ip": ["443"] }
],
"ssh": [
  { "action": "check", "src": ["autogroup:member"], "dst": ["tag:server"], "users": ["autogroup:nonroot", "root"] }
]
```

A primeira grant mantém o acesso à própria VM, inclusive o DNS do Pi-hole.

## 2. Tag na VM

Em **Machines > NOME-DA-VM > ⋯ > Edit ACL tags**, adicione `tag:server`.

- Desfazer exige autenticar a máquina de novo.
- O IP da VM não muda, então o DNS do tailnet continua apontando para o Pi-hole.
- O Taildrop deixa de funcionar nessa máquina.

Mantenha a sessão atual aberta e teste uma **nova** conexão SSH de outro aparelho antes de continuar.

## 3. Criar os Services

Em [Services](https://console.tailscale.com/admin/services) > **Advertise > Define a Service**, crie
`vault`, `dockhand`, `beszel`, `pihole`, `homepage` e `nokori`, todos com o endpoint `tcp:443`.

O campo de tags do formulário é opcional e fica em branco: a política já cita cada Service pelo nome.

## 4. Anunciar na VM

```bash
sudo tailscale serve --service=svc:vault    --https=443 127.0.0.1:8222
sudo tailscale serve --service=svc:dockhand --https=443 127.0.0.1:8300
sudo tailscale serve --service=svc:beszel   --https=443 127.0.0.1:8090
sudo tailscale serve --service=svc:pihole   --https=443 127.0.0.1:8080
sudo tailscale serve --service=svc:homepage --https=443 127.0.0.1:3000
sudo tailscale serve --service=svc:nokori   --https=443 127.0.0.1:8400
```

No painel, abra cada Service e **aprove** o host pendente. Teste as URLs a partir de outro aparelho.

> O Dockhand controla o Docker da máquina inteira: mantenha o login ligado e não use `tailscale funnel`.

## 5. Ajustar as aplicações

### Vaultwarden

> Passkey ou chave de segurança usada como 2FA fica presa ao domínio antigo. Antes de trocar, ative
> um app autenticador (TOTP) e guarde o código de recuperação.

```bash
cd ~/homelabless
task backup:run -- vw
# em vw/.env: DOMAIN=https://vault.SEU-TAILNET.ts.net
(cd vw && docker compose up -d)
```

Troque a URL do servidor nos apps e extensões do Bitwarden (talvez peça login de novo).

### Beszel

```bash
# em beszel/.env: APP_URL=https://beszel.SEU-TAILNET.ts.net
(cd ~/homelabless/beszel && docker compose up -d)
```

Dockhand e Pi-hole não precisam de mudança. O DNS do Pi-hole continua no IP da VM; o Service é só
para o painel.

## 6. Desligar as portas antigas

Só depois de tudo testado:

```bash
sudo tailscale serve --https=8443 off
sudo tailscale serve --https=8444 off
sudo tailscale serve --https=8445 off
tailscale serve status
```

## Voltar atrás e remover

Para voltar a um endereço com porta, publique de novo e restaure o valor antigo no `.env`:

```bash
sudo tailscale serve --bg --https=8443 http://127.0.0.1:8222   # Vaultwarden
sudo tailscale serve --bg --https=8444 http://127.0.0.1:8300   # Dockhand
sudo tailscale serve --bg --https=8445 http://127.0.0.1:8090   # Beszel
```

Para remover um Service desta máquina:

```bash
sudo tailscale serve drain svc:NOME    # espere as conexões fecharem
sudo tailscale serve clear svc:NOME
```

Referência: [documentação do Tailscale Services](https://tailscale.com/docs/features/tailscale-services).
