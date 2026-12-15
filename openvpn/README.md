# OpenVPN app template

Host stack `openvpn` (customer `_host_`, admin/VPN access to the whole server,
with internal split DNS) or per-customer stack `openvpn_c_<customer>`. VPN is
optional; a customer may run WireGuard, OpenVPN, both, or neither. This directory is the template
only — it does not deploy a stack, change Traefik's static config, open or
rebind host port 443, or install/configure sslh.

## Image

`hwdsl2/openvpn-server` pinned to the multi-arch digest of `latest` as of
2026-12-01 (UTC; OpenVPN 2.6.23, OpenSSL 3.5). The image only has a `latest` tag and
old digests disappear on rebuild: when a pull of the pinned digest fails, pin the
new one in `profile.template`:

```
hwdsl2/openvpn-server:latest@sha256:d48ed3372b0bb0761de965f9e24177213baeb68a353b61311d9d0992553c5cca
```

Why this image:

- Actively maintained (Lin Song / hwdsl2; last push 2026-11-09). Alpine 3.23,
  current OpenVPN, EasyRSA, AES-128-GCM, SHA256, tls-crypt.
- Official multi-arch images: `linux/amd64`, `linux/arm64`, `linux/arm/v7`.
  Required for the CAX11 (ARM) host.
- Client lifecycle via `ovpn_manage` (add / list / revoke).
- `kylemanna/openvpn` is unmaintained. The well-kept fork `lisenet/openvpn`
  publishes amd64 only. linuxserver OpenVPN-AS is deprecated. `d3vilh/openvpn-server`
  last released in 2024.

The image hardcodes the VPN subnet `10.8.0.0/24` and a full-tunnel
`redirect-gateway`. A small entrypoint shim patches `server.conf` on every
start to the allocated `10.51.<n>.0/24` and split-tunnel routes, and the
isolation firewall drops anything except this customer's Docker network.

Anonymous usage pings of the image are disabled (`VPN_DISABLE_USAGE_COUNTS=1`).

## Options

| Variable | Values / default | Role |
|----------|------------------|------|
| `VOLUME_MODE` / `SPRW__VOLUME_MODE` | `bind` (default), `named_bind`, `managed` | Where `/etc/openvpn` is stored |
| `OVPN_TRANSPORT` | `udp1194` (default), `tcp443_tls` | How clients reach the server |
| `OVPN_PORT` | `1194` | Container listen port; also the host UDP port when `udp1194` |
| `OVPN_HOSTNAME` | `vpn.<customer DOMAIN>` | Public TLS name for `tcp443_tls` (`HostSNI`) |
| `LETSENCRYPT_METHOD` | `acme` (default), `dns01` | Traefik certresolver for the TCP router (`letsencrypt` or `letsencrypt-dns`) |
| `OVPN_MEM_LIMIT` | `256m` | compose `mem_limit` |
| `OVPN_ENDPOINT` | auto (host IPv4 or FQDN) | `remote` in client profiles for `udp1194` |
| `OVPN_SUBNET_INDEX` | auto 1–254 | Shared `<n>` with WireGuard |
| `OVPN_IPV4_CIDR` | `10.51.<n>.0/24` | Client subnet (see `../wireguard/SUBNETS.md`) |
| `OVPN_DNS` | `1.1.1.1,9.9.9.9` | Two resolvers pushed to clients |
| `OVPN_CLIENT_NAME` | `initial` | First cert the image creates on first start (revoked after the first named client) |
| `EXTERNAL_ACCESS` | `false` | No Traefik HTTP router (TCP labels are attached independently for `tcp443_tls`) |

Jinja2 in `compose.yaml.template` branches on `SPRW__VOLUME_MODE`,
`SPRW_OVPN_TRANSPORT` and `SPRW__LETSENCRYPT_METHOD`.

Option enum for Docusaurus buttons: `OVPN_TRANSPORT` = `udp1194` | `tcp443_tls`.

## Transport: UDP 1194 vs TCP 443 (TLS)

- **`udp1194`**: publishes `!!OVPN_PORT!!/udp` on the host. `install.sh` opens
  that UDP port in ufw if ufw is active; with nftables or firewalld it prints the rule
  to add (see "Firewall: ufw, nftables, firewalld" below; same idea as WireGuard). Suitable
  when the client's network allows UDP 1194. The container is only on
  `c_<customer>-net`.

- **`tcp443_tls`**: for hotels and other networks that only allow TCP 443.
  OpenVPN listens on **TCP !!OVPN_PORT!! inside the container** (default 1194).
  **No host port is published.** Traefik already owns public 443 (`websecure`).
  The stack joins `proxy-shared` and adds a TCP router:

  `HostSNI(\`!!OVPN_HOSTNAME!!\`)` + `tls=true` +
  `tls.certresolver=letsencrypt` (or `letsencrypt-dns`).

  Traefik **terminates TLS** with a Let's Encrypt certificate and forwards
  **plain OpenVPN TCP** to the container. This is the simpler path: no stunnel
  sidecar on the server, no extra certificates in the stack, and several
  customers can share host 443 because Traefik routes by SNI.

  Raw OpenVPN TCP does **not** start with a TLS ClientHello, so Traefik cannot
  see SNI without a wrapper on the **client**. `ovpnadmin.sh export-client`
  writes a bundle: rewritten `.ovpn` (connects to `127.0.0.1:14194`), a
  stunnel client config (connects to `!!OVPN_HOSTNAME!!:443` with SNI and
  certificate checks), and setup notes for Linux, Windows, macOS, Android and
  iOS. Standard OpenVPN clients cannot do this TLS wrapping natively.

  This template must not be used as a reason to change Traefik's static
  config, the firewall for 443, or to install sslh. At deploy time (later)
  only Docker labels are added; `websecure` is already listening on 443.
  DNS for `OVPN_HOSTNAME` must point at the host so HTTP-01 (port 80) can
  issue the certificate. The current Traefik static config has the
  `letsencrypt` HTTP-01 resolver, not `letsencrypt-dns`.

## Firewall: ufw, nftables, firewalld

`install.sh` only **detects** the host firewall; it never writes into firewall files.

- **ufw** active (UDP transport): `ufw allow <port>/udp` is added (as before).
- **nftables** active (`nftables.service`; the default of our customer guide on Debian 12/13):
  nothing is changed, the script prints the exact rule. Docker publishes `<port>/udp`
  with DNAT, so the packet passes the **forward** chain, not input. If your rules block
  published Docker ports (e.g. `ct status dnat drop`), add this line BEFORE the drop rule in
  `/etc/nftables.conf` (chain `forward`):

  ```
  ct status dnat ct original protocol udp ct original proto-dst <port> accept comment "OpenVPN"
  ```

  Then check and apply:

  ```
  nft -c -f /etc/nftables.conf && systemctl reload nftables
  ```

  Always `reload`, never `restart` or `stop`: that flushes the Docker and fail2ban rules.
  With host networking (not used here) or without Docker DNAT the rule is
  `udp dport <port> accept` in the input chain.
- **firewalld** active: the script prints
  `firewall-cmd --permanent --add-port=<port>/udp && firewall-cmd --reload`.
- `tcp443_tls`: no firewall change at all (Traefik already owns 443).

## Client certificates

There is no web UI (unlike wg-easy). After deploy, on the host:

```
ovpnadmin.sh add-client <name>           # then revokes the auto-created "initial" cert
ovpnadmin.sh export-client <name> <dir>  # writes files, chmod 600, never printed
ovpnadmin.sh list
ovpnadmin.sh revoke-client <name>
ovpnadmin.sh revoke-initial              # same policy, for a manual retry
ovpnadmin.sh status
```

The image always creates one first client (`OVPN_CLIENT_NAME`, default
`initial`) when PKI is initialised. After the first **named** client is
added, `add-client` revokes `initial` automatically. `revoke-initial` refuses
to run if no other issued client exists. PKI and `.ovpn` files live under the
data volume and must not be committed.

## Install (later, not done by this change)

```
<generator> openvpn add <customer>
<generator> openvpn add <customer> --var OVPN_TRANSPORT=tcp443_tls
<generator> openvpn add <customer> --var OVPN_TRANSPORT=tcp443_tls --var OVPN_HOSTNAME=vpn.example.com
```

`install.sh` is idempotent, refuses `_host_`, reuses the shared
`vpn-subnets.conf` index, and does not overwrite an existing `vpn.env` or PKI.
For `tcp443_tls` it defaults `OVPN_HOSTNAME` to `vpn.<customer DOMAIN>` and
requires a DNS name (not an IP).

## Files

| File | Purpose |
|------|---------|
| `compose.yaml.template` | Stack (Jinja2 for transport + volume mode + certresolver) |
| `docker-env.template` | Non-secret values sent to Komodo |
| `profile.template` | Defaults and placeholders (option enums for Docusaurus) |
| `install.sh.template` | Host prep before Komodo deploy |
| `ovpnadmin.sh.template` | Client cert helper, revoke-initial, TLS bundle export |
| `CLIENT-TLS.md` | Client stunnel instructions (placeholders filled on export) |
| `stunnel-client.conf.template` | Reference stunnel client config |
| `entrypoint.sh` | PATH + image `run.sh` |
| `openvpn-shim.sh` | Runs patch + firewall, then real `openvpn` |
| `patch-config.sh` | Custom subnet + split-tunnel in `server.conf` |
| `ovpn-firewall.sh` | Isolation iptables loop |

## Decisions already taken

1. Public 443 is handled by **Traefik with a per-customer hostname**
   (`HostSNI`), not sslh.
2. **Several customers** may use TCP 443 at once (unique `OVPN_HOSTNAME` each).
3. The auto-created **`initial` client is revoked** after the first named
   client certificate is added.
4. The image stays **pinned to the `latest` digest** (the image has no other
   tags).

## Open questions

- HTTP-01 for a TCP-only Traefik router is expected to work (the challenge
  uses entrypoint `web` on port 80, independent of the TCP router). It has
  not been tested with a live stack yet. If issuance fails, a tiny HTTP
  router on the same hostname can be added later (watch ALPN vs the TCP
  router).
- The Traefik static config does not currently define `letsencrypt-dns`.
  The `dns01` option is templated like other apps, but will not work until
  that resolver exists. Out of scope here.
- Android and iOS have no comfortable TLS-wrapper client. Is
  `tcp443_tls` accepted as desktop-first, with UDP/WireGuard on mobile?
- Default hostname `vpn.<customer DOMAIN>`: ok, or should each customer
  pick a name up front?

## Notes from the first live install (2026-12-01)

- First install of a customer: seed `SPRW_OVPN_SUBNET_INDEX`, `SPRW_OVPN_IPV4_CIDR`
  and `SPRW_OVPN_ENDPOINT` in the persistent config (or pass `--var`) before
  `<generator> openvpn add`. `<generator>` otherwise bakes unresolved `!!...!!` text into
  `install.sh` (same behaviour as the wireguard template). Use the index the
  customer already has in `vpn-subnets.conf`, so OpenVPN and WireGuard share `<n>`.
- The image script resets `PATH` and ends with `exec openvpn`, so a PATH shim is
  ignored. `entrypoint.sh` now runs a patched copy of the image script whose
  final `exec` goes through `openvpn-shim.sh`.
- The image pushes full-tunnel DNS (`dhcp-option DNS`, `block-outside-dns`) and
  IPv6 settings. `patch-config.sh` removes them: with a split tunnel they cut
  name resolution on Windows. Only the customer network is pushed as a route.
- Reachability from the tunnel: the customer network (`c_<customer>-net`) and the
  Docker host at the network gateway (e.g. `172.23.0.1`: sshd, Traefik 443).
  Services bound to `127.0.0.1` on the host are not reachable directly; use
  `ssh -L` over the tunnel or publish them on the gateway address.

## Fixed client address and host access (backup target over the tunnel)

A client that is a *server* in the tunnel (e.g. a Synology running restic's
rest-server, dialling in as OpenVPN client) needs a fixed tunnel address and the
host must be able to reach it:

```
ovpnadmin.sh add-client synology
ovpnadmin.sh set-client-ip synology 10.51.1.200      # ccd/<name>: ifconfig-push, no customer-net route
ovpnadmin.sh export-client synology <dir> --split    # + ca.crt, crt, key, tc.key, *-noinline.ovpn (DSM)
```

- `patch-config.sh` enables `client-config-dir ccd` (relative, under `/etc/openvpn/server`)
  and `keepalive 10 60`.
- `ovpn-firewall.sh` (in the container) masquerades traffic from the customer network
  *into* the tunnel (client sees the server's tunnel address 10.51.<n>.1 as source) and
  no longer forwards between VPN clients.
- `ovpn-hostroute.sh` + `<stack>-hostroute.service` (written by `install.sh`) keep a host
  route `10.51.<n>.0/24 via <container IP>`. With `SPRW_OVPN_HOST_ACCESS_NETWORKS` (Docker
  networks, e.g. `backup_default`) and `SPRW_OVPN_HOST_ACCESS_DST` (tunnel destinations)
  in the persistent config, those networks may reach the destinations (own `DOCKER-USER`
  and nat chains, host masquerade). ufw and nftables are not touched.

## Host stack with internal DNS (`openvpn`, customer `_host_`)

```
<generator> openvpn add _host_ --var OVPN_IPV4_CIDR=10.51.1.0/24 --var OVPN_ENDPOINT=<public IP or FQDN> \
    --var OVPN_DOCKER_NETWORK=vpn-shared --var OVPN_INTERNAL_DNS=true \
    [--var OVPN_HOST_ACCESS_NETWORKS=backup_default --var OVPN_HOST_ACCESS_DST=<NAS tunnel IP>] \
    [--var OVPN_DNS_EXCLUDE="<mail host names>"]
```

- Network `vpn-shared` (`OVPN_DOCKER_SUBNET`, default `172.31.251.0/24`) is created
  by install.sh: `.1` Docker host (Traefik on 443 via the published port), `.2`
  OpenVPN (`OVPN_SERVER_ADDR`), `.3` CoreDNS (`OVPN_DNS_ADDR`, image pinned in
  `profile.template`). The subnet lies inside `172.16.0.0/12`, which every
  IP-restricted router in the templates allows; VPN traffic reaches Traefik with
  the OpenVPN container address as source.
- CoreDNS (`<data>/dns/Corefile`) answers the names in `<data>/dns/internal.hosts`
  with `OVPN_DNS_TARGET` (default: gateway of the stack network) and forwards
  everything else to `OVPN_DNS`. No published port; `acl` allows only the stack
  network and the VPN subnet. AAAA for these names is answered empty, so clients
  do not bypass the tunnel over IPv6.
- `internal.hosts` is rebuilt every minute by `<stack>-hostroute.service` from the
  `Host(\`...\`)` rules of the running containers (minus `OVPN_DNS_EXCLUDE`; keep
  mail hosts public so IMAP/SMTP do not arrive from a Docker address).
- Pushed to clients: the route of the stack network, `dhcp-option DNS <.3>` and one
  `dhcp-option DOMAIN <d>` per domain in `OVPN_DNS_DOMAINS` (auto: registrable
  domains of the Traefik host names at install time; a new domain needs a
  redeploy). OpenVPN Connect and OpenVPN GUI then use the resolver only for these
  domains (split DNS).
- Clients that must not get DNS (e.g. a NAS): `ovpnadmin.sh set-client-ip` writes a
  ccd file with `push-remove "dhcp-option"` and without the stack-network route.
- Moving from a customer stack: stop the old stack, copy `data/` (PKI, ccd,
  clients) and `secrets/vpn.env`, `add` the host stack, run `set-client-ip` again
  for fixed clients, then `purge` the old stack. Existing profiles keep working
  (same remote, port, CA, tls-crypt key).

## Static DNS names

`SPRW_OVPN_DNS_STATIC` (persistent config), comma separated `name=ip`, e.g.
`hetzner1.lampiphant.de=172.31.251.1,hetzner1=172.31.251.1`. The hostroute service
appends these lines every time it regenerates `dns/internal.hosts`. Apply with
`<generator> openvpn install _host_` (no container restart) and restart
`<stack>-hostroute.service`; `redeploy` does not re-run install.sh.
A bare short name is answered by the resolver, but a Windows client only asks the
VPN resolver for names under the pushed `DOMAIN` suffixes, so use the FQDN.
