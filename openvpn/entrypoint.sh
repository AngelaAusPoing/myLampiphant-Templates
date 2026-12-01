#!/bin/sh
# Wrapper around the image CMD (/opt/src/run.sh). The image script resets PATH
# and ends with "exec openvpn ...", so a PATH shim does not work. Instead run a
# copy whose final exec points at our shim, which patches server.conf (custom
# subnet, split-tunnel, modern ciphers) and starts the isolation firewall just
# before OpenVPN is exec'd. Never prints keys.
set -e
RUN=/tmp/run-patched.sh
sed 's#^exec openvpn #exec /opt/mylampiphant/bin/openvpn #' /opt/src/run.sh > "$RUN"
grep -q '^exec /opt/mylampiphant/bin/openvpn ' "$RUN" || { echo "entrypoint: image run.sh layout changed, shim not applied" >&2; exit 1; }
chmod 700 "$RUN"
exec bash "$RUN"
