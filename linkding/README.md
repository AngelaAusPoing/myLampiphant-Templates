# linkding

Per-customer bookmark manager: stack `linkding_c_<customer>`, default domain `links.<domain>`.
Image: `sissbruecker/linkding:1.47.0` (official, linux/amd64 + linux/arm64 + linux/arm/v7).
Database: SQLite inside the data volume (official default, fully supported).

Why per customer: one bookmark library per customer is enough; a second instance per domain would only cost RAM and split the bookmarks.

The `-plus` image (HTML snapshots via Chromium) and the experimental Alpine tags are not used. Pin the version; do not use `latest`.

## RAM

Typically well under 200 MB idle. Default `mem_limit` 256m.

## Options

| Variable | Values | Default | Effect |
|---|---|---|---|
| `AUTH` | `plain` \| `proxy` | `plain` | `plain`: linkding's own accounts (initial admin from the persistent config). `proxy`: Authelia (LDAP) via Traefik ForwardAuth and `LD_ENABLE_AUTH_PROXY`. Requires the host app `authelia`. The `/api` path stays without Authelia so browser extensions can use an API token. |
| `EXTERNAL_ACCESS` | `true` \| `false` | `true` | `false`: only `IPALLOW_RANGES` (VPN/LAN) |
| `HTTP_REDIRECT` | `true` \| `false` | `true` | HTTP→HTTPS |
| `LETSENCRYPT_METHOD` | `acme` \| `dns01` | `acme` | certificate resolver |
| `VOLUME_MODE` | `bind` \| `named_bind` \| `managed` | `bind` | where the SQLite data lives |

The initial admin password is generated into the persistent config (`/opt/docker-data/<customer>/_config_/linkding_c_<customer>.env`) and is never printed. It is not asked again after the first start if the user already exists.

```bash
<generator> linkding add <customer>
<generator> linkding add <customer> --var APPDOMAIN=links.example.com --var AUTH=proxy
```
