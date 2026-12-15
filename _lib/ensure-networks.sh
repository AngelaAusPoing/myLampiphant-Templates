#!/bin/bash
# ensure-networks.sh - public helper of the templates: creates the shared Docker
# networks idempotently with fixed subnets (network scheme 10.19.0.0/16).
#
# Usage (from a generated install.sh):
#   source <template root>/_lib/ensure-networks.sh
#   ensure_shared_networks
#   ensure_customer_network "<customer>"
#   ensure_mylampiphant_networks "<customer>"   # both
#
# Or: bash _lib/ensure-networks.sh [customer]
#
# Shared networks and their fixed subnets (new servers):
#   proxy-shared     10.19.20.0/24  bridge           - created by the traefik install.sh; here only checked
#   komodo-internal  10.19.21.0/24  internal bridge  - created by the komodo install.sh; created here if missing
#   vpn-shared       10.19.32.0/24  bridge           - created by the openvpn install.sh; here only checked
#   ldap-shared      10.19.129.0/24 internal bridge  (directory, no internet)
#   mail-shared      10.19.130.0/24 internal bridge  (IMAP/SMTP between stacks, no internet)
#   jitsi-shared     10.19.131.0/24 bridge           (shared JVB + customer Prosodies; not internal)
#   c_<customer>-net                bridge           (apps need outbound access; subnet from the Docker pool; not for _host_)
#
# Policy: an existing network is never changed. If its subnet differs from the
# fixed subnet above, or it is not a bridge (e.g. an older overlay network),
# a warning is printed and the network is left as it is.

_ensure_bridge_network() {
    local name="$1" subnet="$2" internal="$3"
    local cur driver is_internal
    if docker network inspect "$name" >/dev/null 2>&1; then
        cur="$(docker network inspect -f '{{range .IPAM.Config}}{{.Subnet}} {{end}}' "$name" 2>/dev/null || true)"
        cur="${cur% }"
        driver="$(docker network inspect -f '{{.Driver}}' "$name" 2>/dev/null || true)"
        is_internal="$(docker network inspect -f '{{.Internal}}' "$name" 2>/dev/null || true)"
        if [ -n "$subnet" ] && [[ " $cur " != *" $subnet "* ]]; then
            echo "WARNING: Docker network ${name} exists with subnet ${cur:-none}, expected ${subnet}. Left unchanged." >&2
        fi
        if [ "$driver" != "bridge" ]; then
            echo "WARNING: Docker network ${name} uses driver ${driver}, expected bridge. Left unchanged." >&2
        elif [ "$is_internal" != "$internal" ]; then
            echo "WARNING: Docker network ${name} has internal=${is_internal}, expected internal=${internal}. Left unchanged." >&2
        fi
        return 0
    fi
    [ "$4" = "check-only" ] && return 0
    local args=(--driver bridge)
    [ "$internal" = "true" ] && args+=(--internal)
    [ -n "$subnet" ] && args+=(--subnet "$subnet")
    docker network create "${args[@]}" "$name" >/dev/null
    echo "Created Docker network ${name}${subnet:+ (${subnet})}"
}

ensure_shared_networks() {
    _ensure_bridge_network "ldap-shared" "10.19.129.0/24" true
    _ensure_bridge_network "mail-shared" "10.19.130.0/24" true
    _ensure_bridge_network "komodo-internal" "10.19.21.0/24" true
    _ensure_bridge_network "jitsi-shared" "10.19.131.0/24" false
    # proxy-shared and vpn-shared are created by the traefik / openvpn install.sh
    # with their configured subnet; only warn if they differ or are no bridge.
    if docker network inspect proxy-shared >/dev/null 2>&1; then
        _ensure_bridge_network "proxy-shared" "10.19.20.0/24" false check-only
    else
        echo "WARNING: Docker network proxy-shared is missing. Not creating it here; install traefik first." >&2
    fi
    if docker network inspect vpn-shared >/dev/null 2>&1; then
        _ensure_bridge_network "vpn-shared" "10.19.32.0/24" false check-only
    fi
}

ensure_customer_network() {
    local customer="${1:-}"
    if [ -z "$customer" ] || [ "$customer" = "_host_" ]; then
        return 0
    fi
    # Regular (non-internal) bridge: WordPress/n8n/Odoo etc. need outbound access.
    _ensure_bridge_network "c_${customer}-net" "" false
}

ensure_mylampiphant_networks() {
    ensure_shared_networks
    ensure_customer_network "${1:-}"
}

# Run when executed, not when sourced
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    ensure_mylampiphant_networks "${1:-}"
fi
