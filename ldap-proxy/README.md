# ldap-proxy

Host app for servers whose customer already runs an LDAP server (for example Synology Directory Server).
A slim HAProxy (TCP mode) joins the internal network `ldap-shared` (10.19.23.0/24) with the alias
**`ldap`**, so every SparrowNet app keeps using `ldap://ldap:389`. HAProxy forwards to the external server,
by default over **LDAPS (636)** with certificate verification.

Alternative to the host app `ldap` (own OpenLDAP). Never run both on one server: both claim the alias `ldap`.

- Image: `haproxy:<version>-alpine`, pinned (default `3.4.9-alpine`, current 3.4 LTS).
- Runs as user `haproxy` (uid 99). Port 389 is allowed via the namespaced sysctl
  `net.ipv4.ip_unprivileged_port_start=389`; all capabilities are dropped.
- `install.sh` writes `/opt/docker-data/_host_/ldap-proxy/haproxy.cfg` once (FORCE_CONFIG=1 rewrites it)
  and creates `ldap-shared` (internal, 10.19.23.0/24) itself. Upstream host, port and SNI come from the stack
  .env (HAProxy expands `"${LDAP_UPSTREAM_HOST}"` etc. at start), so changing them needs only a redeploy.
- Network `<STACKNAME>_egress` (bridge) gives HAProxy the route to the external server.
- No secrets in this stack: each app binds with its own read-only DN/password.

## Options

| Variable | Values | Default | Meaning |
|---|---|---|---|
| `TLS` | `true`, `false` | `true` | LDAPS to the upstream or plain LDAP |
| `TLS_VERIFY` | `required`, `none` | `required` | `none` only for self-signed LAN certificates |
| `UPSTREAM_HOST` | IP/host | - | external LDAP server |
| `UPSTREAM_PORT` | port | `636` | 636 LDAPS, 389 plain |
| `UPSTREAM_SNI` | host name | - | name in the server certificate |

TLS and TLS_VERIFY change haproxy.cfg: rerun install.sh with FORCE_CONFIG=1, then redeploy.

## DN layout

The external server keeps its own layout. Synology Directory Server uses
`cn=users,<base>` and `cn=groups,<base>` (not `ou=people,o=<customer>,...`), so set the base DN,
bind DN and filters of each app accordingly.

## Test

```bash
docker logs <STACKNAME>     # "Server ldap_upstream/upstream is UP" = TLS + certificate OK
docker run --rm --network ldap-shared alpine sh -c 'apk add -q openldap-clients && ldapsearch -x -H ldap://ldap:389 -D "<bind-dn>" -W -b "<base-dn>" -s base'
```
