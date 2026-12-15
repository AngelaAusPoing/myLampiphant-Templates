# stirling-pdf

Per-customer PDF toolbox: stack `stirling-pdf_c_<customer>`, default domain `pdf.<domain>`.
Image: `stirlingtools/stirling-pdf:3.5.0` (official, linux/amd64 + linux/arm64).
The `ultra-lite` tag (`3.5.0-ultra-lite`) is an option: core PDF tools only, no OCR/Office/HTML/ebook, and no login.

Why per customer: one toolbox per customer is enough; a second instance per domain would only cost RAM (the full image is already heavy).

## RAM

Official suggestion: 4 GB for the full image, 2 GB for ultra-lite. Those values are the template defaults for `MEM_LIMIT`. Heavy conversions may need the full amount.

## Login

The full image has login on by default. The official first-start account would be `admin` / `stirling` unless `SECURITY_INITIALLOGIN_*` is set, so this template generates a password into the persistent config and never prints it. After the first start the values are ignored once users exist. Open the URL, finish the setup wizard if it appears, and restart the stack when the wizard asks (official requirement).

The ultra-lite image has no login. Use `AUTH_PROTECT=true` (Authelia) and/or `EXTERNAL_ACCESS=false` so the tools are not open to the internet.

## Options

| Variable | Values | Default | Effect |
|---|---|---|---|
| `IMAGE_VARIANT` | `full` \| `ultra-lite` | `full` | Selects the pinned image tag and the default memory limit. |
| `AUTH_PROTECT` | `true` \| `false` | `false` | Traefik ForwardAuth via the host Authelia (LDAP). Extra login in front of the full image; recommended for ultra-lite. |
| `EXTERNAL_ACCESS` | `true` \| `false` | `true` | `false`: only `IPALLOW_RANGES` (VPN/LAN) |
| `HTTP_REDIRECT` | `true` \| `false` | `true` | HTTP→HTTPS |
| `LETSENCRYPT_METHOD` | `acme` \| `dns01` | `acme` | certificate resolver |
| `VOLUME_MODE` | `bind` \| `named_bind` \| `managed` | `bind` | configs, logs, customFiles, pipeline, storage, tessdata |

```bash
<generator> stirling-pdf add <customer>
<generator> stirling-pdf add <customer> --var APPDOMAIN=pdf.example.com --var IMAGE_VARIANT=ultra-lite --var AUTH_PROTECT=true
```
