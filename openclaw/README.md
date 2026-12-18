# openclaw

[OpenClaw](https://github.com/openclaw/openclaw) gateway: AI agents with tools, Control UI in the browser.
One stack per customer: `openclaw_c_<customer>`.

- Image: `ghcr.io/openclaw/openclaw:<version>`, pinned (default `2026.12.15`; tags have no `v`), never a moving tag.
- All configurable values are in the stack `.env` (`SPRW_*`, Komodo: Environment field); compose.yaml only
  references them. Fixed are the container paths and port 18789, as in the official compose file.
- Runs as user `node` (1000:1000). Data: `/opt/docker-data/<customer>/openclaw_c_<customer>/{config,workspace,secrets}`.
- `install.sh` writes `config/openclaw.json` once (never overwritten):
  - `gateway.mode: "local"`, `gateway.bind: "lan"`, `gateway.publicOrigin: "https://<APPDOMAIN>"`
  - `gateway.auth.mode: "token"`; the token comes from `OPENCLAW_GATEWAY_TOKEN` (stack .env)
  - with `OLLAMA=true`: `models.providers.ollama` with `baseUrl: "http://ollama:11434"` (no `/v1`),
    `api: "ollama"`, `apiKey: "ollama-local"` (marker for a private host, not a secret)
- `gateway.controlUi.allowedOrigins` is not set: it defaults to `gateway.publicOrigin`.
- Uses the host app **ollama** over `ollama-shared`. Install ollama first.
- Reached through Traefik (container port 18789). Default `EXTERNAL_ACCESS=false`: agents can run tools,
  so keep the Control UI behind the IP allow list (VPN, LAN) in addition to the token.

## Options

| Variable | Values | Default | Meaning |
|---|---|---|---|
| `OLLAMA` | `true`, `false` | `true` | use the host Ollama |
| `EXTERNAL_ACCESS` | `true`, `false` | `false` | public or only `IPALLOW_RANGES` |
| `LETSENCRYPT_METHOD` | `acme`, `dns01`, `http01` | `acme` | Traefik certificate resolver |
| `MEM_LIMIT` | e.g. `2g` | `2g` | container memory limit |
| `GATEWAY_TOKEN` | random | generated | login token for the Control UI |

## First login and device approval

1. Open https://<APPDOMAIN> and enter SPRW_OPENCLAW_GATEWAY_TOKEN.
2. Approve the browser once on the host:
   docker exec <STACKNAME> node dist/index.js devices approve <DEVICE_ID>
   (docker exec <STACKNAME> node dist/index.js devices list shows pending devices and their IDs)
3. install.sh writes the Traefik IP (network proxy-shared) into gateway.trustedProxies if Traefik is running;
   otherwise add it later.

Planned: with Core-Plus LDAP/SSO, switch to gateway.auth.mode: "trusted-proxy".

## Gateway token

Generate it on the server and put it only into the stack environment (never into git):

```bash
openssl rand -hex 32
```
