#!/bin/sh
# After the image has generated (or loaded) /etc/openvpn/server/server.conf,
# apply the myLampiphant subnet and split-tunnel routes. Idempotent.
# Never prints certificates, keys or client profiles.
set -eu

CONF=/etc/openvpn/server/server.conf
FIREWALL=/opt/mylampiphant/firewall.conf

if [ ! -f "$CONF" ]; then
    echo "patch-config: server.conf not present yet, skipping."
    exit 0
fi

OVPN_NET="10.8.0.0"
OVPN_MASK="255.255.255.0"
CUSTOMER_NET=""
CUSTOMER_MASK=""
OVPN_PORT=""
OVPN_PROTO=""

if [ -f "$FIREWALL" ]; then
    # shellcheck disable=SC1090
    . "$FIREWALL"
fi

OVPN_NET="${OVPN_NET:-10.8.0.0}"
OVPN_MASK="${OVPN_MASK:-255.255.255.0}"

tmp="$(mktemp)"
# Drop full-tunnel pushes and any previous myLampiphant route/marker lines;
# they are rewritten below.
grep -v -E '^keepalive |^client-config-dir |^push "redirect-gateway|^# myLampiphant:|^push "route |^push "dhcp-option DNS|^push "dhcp-option DOMAIN|^push "block-outside-dns|^push "block-ipv6|^push "ifconfig-ipv6|^cipher |^data-ciphers |^tls-version-min ' "$CONF" > "$tmp" || true

# Replace the VPN subnet (image default is 10.8.0.0/24).
if grep -qE '^server ' "$tmp"; then
    sed -i "s/^server .*/server ${OVPN_NET} ${OVPN_MASK}/" "$tmp"
else
    printf 'server %s %s\n' "$OVPN_NET" "$OVPN_MASK" >> "$tmp"
fi

if [ -n "${OVPN_PORT:-}" ]; then
    if grep -qE '^port ' "$tmp"; then
        sed -i "s/^port .*/port ${OVPN_PORT}/" "$tmp"
    fi
fi
if [ -n "${OVPN_PROTO:-}" ]; then
    if grep -qE '^proto ' "$tmp"; then
        sed -i "s/^proto .*/proto ${OVPN_PROTO}/" "$tmp"
    fi
fi

{
    echo "# myLampiphant: split-tunnel and custom subnet (patched, do not add redirect-gateway)"
    # Modern crypto: AEAD only (AES-256-GCM, ChaCha20-Poly1305), TLS >= 1.2.
    # The image default (AES-128-GCM) and its full-tunnel pushes (DNS,
    # block-outside-dns, IPv6) are removed above: with a split tunnel they
    # would break name resolution on the client.
    echo "cipher AES-256-GCM"
    echo "data-ciphers AES-256-GCM:CHACHA20-POLY1305"
    echo "tls-version-min 1.2"
    # Dead peers are detected after 60 s (server and, via push, clients).
    echo "keepalive 10 60"
    # Per-client settings (fixed tunnel IP, route overrides) live in
    # <data>/server/ccd/<client common name>; created by ovpnadmin.sh set-client-ip.
    # Relative path: resolved from the working directory /etc/openvpn/server, which
    # stays readable after OpenVPN drops privileges to nobody.
    echo "client-config-dir ccd"
    if [ -n "${CUSTOMER_NET:-}" ] && [ -n "${CUSTOMER_MASK:-}" ]; then
        printf 'push "route %s %s"\n' "$CUSTOMER_NET" "$CUSTOMER_MASK"
    fi
    # The VPN subnet itself needs no pushed route (topology subnet adds it).
    # Internal DNS (host stack): split DNS. OpenVPN Connect / OpenVPN GUI send only
    # queries for the DOMAIN suffixes to this resolver; everything else keeps the
    # local DNS. The resolver sits inside the pushed stack-network route.
    # Clients with a ccd "push-remove dhcp-option" (e.g. a NAS) get none of this.
    if [ "${OVPN_INTERNAL_DNS:-false}" = true ] && [ -n "${OVPN_DNS_ADDR:-}" ]; then
        printf 'push "dhcp-option DNS %s"\n' "$OVPN_DNS_ADDR"
        for d in ${OVPN_DNS_DOMAINS:-}; do
            printf 'push "dhcp-option DOMAIN %s"\n' "$d"
        done
    fi
} >> "$tmp"

mkdir -p "$(dirname "$CONF")/ccd"
chmod 755 "$(dirname "$CONF")/ccd"
cat "$tmp" > "$CONF"
rm -f "$tmp"
echo "patch-config: applied subnet ${OVPN_NET}/${OVPN_MASK} and split-tunnel routes."

# Client profiles created later by ovpn_manage start from client-common.txt.
CC=/etc/openvpn/server/client-common.txt
if [ -f "$CC" ]; then
    sed -i -E -e '/^cipher /d' -e '/^data-ciphers /d' -e '/^tls-version-min /d' "$CC"
    printf 'cipher AES-256-GCM\ndata-ciphers AES-256-GCM:CHACHA20-POLY1305\ntls-version-min 1.2\n' >> "$CC"
fi
