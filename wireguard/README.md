# WireGuard app template

Stack `wireguard_c_<customer>` (image wg-easy, UI only on 127.0.0.1, reached by SSH tunnel).
Subnets: see `SUBNETS.md`. Files: `compose.yaml.template`, `install.sh.template`, `wgadmin.sh.template`, `wg-firewall.sh`.

## Firewall: ufw, nftables, firewalld

`install.sh` only **detects** the host firewall; it never writes into firewall files.

- **ufw** active: `ufw allow <port>/udp` is added (as before).
- **nftables** active (`nftables.service`; the default of our customer guide on Debian 12/13):
  nothing is changed, the script prints the exact rule. Docker publishes `<port>/udp`
  with DNAT, so the packet passes the **forward** chain. If your rules block published Docker
  ports (e.g. `ct status dnat drop`), add this line BEFORE the drop rule in
  `/etc/nftables.conf` (chain `forward`):

  ```
  ct status dnat ct original protocol udp ct original proto-dst <port> accept comment "WireGuard"
  ```

  Then check and apply:

  ```
  nft -c -f /etc/nftables.conf && systemctl reload nftables
  ```

  Always `reload`, never `restart` or `stop` (that flushes the Docker and fail2ban rules).
- **firewalld** active: the script prints
  `firewall-cmd --permanent --add-port=<port>/udp && firewall-cmd --reload`.
