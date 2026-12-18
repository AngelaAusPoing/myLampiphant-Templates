# open-webui

Web UI for local LLMs ([Open WebUI](https://github.com/open-webui/open-webui)).
One stack per customer: `open-webui_c_<customer>`.

- Image: `ghcr.io/open-webui/open-webui:<version>`, pinned (default `v0.14.3`), never `latest` or `main`.
- All values are in the stack `.env` (`SPRW_*`, Komodo: Environment field); compose.yaml only references them.
- Uses the host app **ollama** over the internal network `ollama-shared` (`http://ollama:11434`).
  Install ollama first.
- Data (SQLite database, uploads, settings): `/opt/docker-data/<customer>/open-webui_c_<customer>/data`.
- Reached through Traefik (container port 8080). With `EXTERNAL_ACCESS=false` only the
  source ranges in `IPALLOW_RANGES` get through (VPN, LAN).

## Options

| Variable | Values | Default | Meaning |
|---|---|---|---|
| `AUTH` | `local`, `none`, `ldap` | `local` | Open WebUI accounts / no login (`WEBUI_AUTH=False`) / host LDAP (`ldap-shared`) |
| `OLLAMA` | `true`, `false` | `true` | use the host Ollama |
| `EXTERNAL_ACCESS` | `true`, `false` | `true` | public or only `IPALLOW_RANGES` |
| `LETSENCRYPT_METHOD` | `acme`, `dns01`, `http01` | `acme` | Traefik certificate resolver |
| `MEM_LIMIT` | e.g. `2g` | `2g` | container memory limit |
| `SECRET_KEY` | random | generated | `WEBUI_SECRET_KEY`, keeps logins valid across restarts |

> **Note:** `AUTH=none` disables the login completely. Use it only with `EXTERNAL_ACCESS=false`.
Open WebUI does not allow switching from `none` to accounts on an existing database
without a fresh start, so decide early.

## Secret key

Generate it on the server and put it into the stack environment (never into git):

```bash
openssl rand -hex 32
```
