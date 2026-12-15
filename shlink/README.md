# shlink

URL shortener, one stack per short domain: `shlink_d_<domain>`, e.g. `shlink_d_go_example_com`.
The short domain is `APPDOMAIN` (the domain argument). The management UI is on a second hostname,
`UI_DOMAIN` (default `ui.<APPDOMAIN>`), so it does not collide with short codes.

Images (official, linux/amd64 + linux/arm64):
- `shlinkio/shlink:5.1.9` — API and redirects
- `shlinkio/shlink-web-client:4.9.1` — self-hosted web UI
- `postgres:16-alpine` — database

## Why the web client is included

Shlink itself is API/CLI only. A domain app for customers needs a browser UI, so the stack includes
the official web client. The official Docker image cannot be served under a path (it would have to
be rebuilt), therefore the UI gets its own hostname. Add a DNS record for `UI_DOMAIN` (a wildcard
covers it).

The API key is **not** pre-injected into the web client. The client is a static app: a preconfigured
`servers.json` would expose the key to every browser that can load the UI (official warning). After
install, enter the API key once in the web client. The key is generated as `INITIAL_API_KEY` and
stored in the persistent config; it is never printed.

CORS is limited to `https://<UI_DOMAIN>` so the UI can call the API. The public hosted UI at
app.shlink.io is not enabled (it would need that origin plus sending the API key to a third party).

`AUTH_PROTECT` (Authelia) applies only to the UI, never to the short URLs. `EXTERNAL_ACCESS=false`
limits both the short domain and the UI to `IPALLOW_RANGES` (for a private shortener).

## Why PostgreSQL, not SQLite

SQLite is built into the image but official docs say it is not for production, and mounting the
SQLite file as a Docker volume is unsupported (data would be lost on recreate). This template uses
a PostgreSQL sidecar, the same pattern as n8n, so short links survive updates.

A GeoLite2 license key is optional. If unset, visit geolocation is off; do not set the variable to
empty. Pass it with `--var GEOLITE_LICENSE_KEY=...` when needed (free MaxMind account).

```bash
<generator> shlink add <customer> go.example.com
<generator> shlink add <customer> go.example.com --var UI_DOMAIN=ui.go.example.com --var AUTH_PROTECT=true
```
