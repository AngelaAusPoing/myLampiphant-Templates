#!/bin/bash
# ovpn-hostroute.sh - host side of the OpenVPN stack (run by a systemd service,
# written by install.sh). Idempotent; never prints secrets.
#
# Makes the VPN client subnet (OVPN_CIDR) reachable FROM the host and, optionally,
# from selected Docker networks, e.g. restic -> rest-server on a Synology that is
# connected as an OpenVPN client with a fixed tunnel address:
#   - route  OVPN_CIDR via <container IP of the openvpn stack> (follows container
#     restarts; re-checked every 20 s)
#   - for each Docker network in HOST_ACCESS_NETWORKS: allow forwarding to
#     HOST_ACCESS_DST (default OVPN_CIDR) and masquerade towards the customer
#     network, so the OpenVPN container accepts it (its isolation firewall only
#     passes sources from the customer network).
# Rules live in their own chains (filter + nat), jumped to from DOCKER-USER and
# POSTROUTING, so they do not touch ufw or Docker rules.
#
# Usage: ovpn-hostroute.sh loop|once|down
set -u

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONF="$DIR/hostroute.conf"
[ -f "$CONF" ] || { echo "ovpn-hostroute: $CONF missing" >&2; exit 1; }
# shellcheck disable=SC1090
. "$CONF"
: "${STACKNAME:?}" "${CUSTOMER_NET:?}" "${OVPN_CIDR:?}"
HOST_ACCESS_NETWORKS="${HOST_ACCESS_NETWORKS:-}"
HOST_ACCESS_DST="${HOST_ACCESS_DST:-$OVPN_CIDR}"
CHAIN="OVPN_HR_$(printf '%s' "$STACKNAME" | cksum | cut -d' ' -f1)"

ipt() { iptables -w 5 "$@"; }

apply_once() {
    local cip iface net cidr dst
    cip="$(docker inspect -f "{{with index .NetworkSettings.Networks \"${CUSTOMER_NET}\"}}{{.IPAddress}}{{end}}" "$STACKNAME" 2>/dev/null)" || return 0
    [ -n "$cip" ] || return 0
    ip route replace "$OVPN_CIDR" via "$cip" || return 0
    iface="$(ip -o route get "$cip" 2>/dev/null | sed -n 's/.* dev \([^ ]*\).*/\1/p' | head -1)"

    # --- forwarding + NAT for the allowed Docker networks (only if configured)
    ipt -N "$CHAIN" 2>/dev/null || true
    ipt -t nat -N "$CHAIN" 2>/dev/null || true
    ipt -F "$CHAIN"; ipt -t nat -F "$CHAIN"
    for net in $HOST_ACCESS_NETWORKS; do
        cidr="$(docker network inspect -f '{{range .IPAM.Config}}{{.Subnet}}{{end}}' "$net" 2>/dev/null | awk '{print $1}')"
        [ -n "$cidr" ] || continue
        for dst in $HOST_ACCESS_DST; do
            ipt -A "$CHAIN" -s "$cidr" -d "$dst" -j ACCEPT
            [ -n "$iface" ] && ipt -t nat -A "$CHAIN" -s "$cidr" -d "$dst" -o "$iface" -j MASQUERADE
        done
        ipt -A "$CHAIN" -s "$OVPN_CIDR" -d "$cidr" -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
    done
    if ipt -S DOCKER-USER >/dev/null 2>&1; then
        ipt -C DOCKER-USER -j "$CHAIN" 2>/dev/null || ipt -I DOCKER-USER 1 -j "$CHAIN"
    fi
    ipt -t nat -C POSTROUTING -j "$CHAIN" 2>/dev/null || ipt -t nat -I POSTROUTING 1 -j "$CHAIN"
}

down() {
    ip route del "$OVPN_CIDR" 2>/dev/null || true
    ipt -D DOCKER-USER -j "$CHAIN" 2>/dev/null || true
    ipt -t nat -D POSTROUTING -j "$CHAIN" 2>/dev/null || true
    for t in filter nat; do ipt -t "$t" -F "$CHAIN" 2>/dev/null; ipt -t "$t" -X "$CHAIN" 2>/dev/null; done
    return 0
}

case "${1:-loop}" in
    once) apply_once ;;
    down) down ;;
    loop) while true; do apply_once || true; sleep 20; done ;;
    *) echo "usage: $0 loop|once|down" >&2; exit 1 ;;
esac
