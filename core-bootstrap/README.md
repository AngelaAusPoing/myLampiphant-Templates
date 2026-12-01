# core-bootstrap

First install of the core apps **Traefik** and **Komodo** on a fresh host.

Every other app is deployed through the Komodo API by the app manager. Traefik
and Komodo have to run before that API exists, so `bootstrap.sh` installs them
without Komodo:

1. renders `traefik/*.template` and `komodo/*.template` (same templates and
   placeholders as the app manager, Jinja2 option blocks, `!!PLACEHOLDER!!`),
2. writes the persistent config once to `/opt/docker-data/_host_/_config_/<app>.env`,
3. runs the generated `install.sh` (directories, networks, random secrets in
   `/opt/docker/_secrets_`, mode 0600, never printed),
4. starts the stack with `docker compose -p <app> up -d`.

```bash
curl -fsSLO https://raw.githubusercontent.com/AngelaAusPoing/myLampiphant-Templates/main/core-bootstrap/bootstrap.sh
less bootstrap.sh            # read it first
bash bootstrap.sh --domain example.com --email admin@example.com
```

`--render-only DIR` shows the generated files without changing the host.
`bash bootstrap.sh --help` lists all options.
