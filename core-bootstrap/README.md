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

## Networks

New servers use one block per server, **10.19.0.0/16**:

| Purpose | Default | Variable |
|---|---|---|
| WireGuard tunnel | 10.19.14.0/24 | WG_IPV4_CIDR (wireguard) |
| OpenVPN tunnel | 10.19.15.0/24 | OVPN_IPV4_CIDR (openvpn) |
| proxy-shared (Traefik) | 10.19.20.0/24 | PROXY_SUBNET (traefik) |
| komodo-internal | 10.19.21.0/24 | INTERNAL_SUBNET (komodo) |
| vpn-shared (OpenVPN Docker network) | 10.19.32.0/24 | OVPN_DOCKER_SUBNET (openvpn) |
| mailnet | 10.19.53.0/24 | MAILNET_SUBNET (mailserver) |
| Docker default-address-pool | 10.19.128.0/17, /24 each | /etc/docker/daemon.json, see daemon.json.example |

Allow lists ("only VPN") default to 10.19.14.0/24,10.19.15.0/24,10.19.32.0/24.

Before creating a network, bootstrap.sh checks it against host addresses and routes,
Docker networks, WireGuard peers, the VPN allocation file and the customer's own
networks (--var NET_KNOWN_NETWORKS=192.168.178.0/24,...). On a collision it stops,
lists the conflicts and suggests a free range (10.219.x, 10.119.x, ...). It never
changes or rebuilds an existing network and never writes /etc/docker/daemon.json.
--render-only prints the same check as a report.
