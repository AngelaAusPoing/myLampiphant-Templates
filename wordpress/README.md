# WordPress (app template)

Official WordPress image (Apache + PHP) with MariaDB LTS, one stack per domain
(`wordpress_d_<domain_normalized>`), routed by Traefik.

## Versions
- `SPRW_WP_IMAGE` default `wordpress:7.2.0-php8.3-apache`: WordPress 7.2.0 on PHP 8.3
  (PHP 8.3 is in security support until end of 2027 and is the PHP line WordPress 7.x is tested
  with). Pinned on purpose, never `latest`. Change the tag in the persistent config to update
  WordPress/PHP (e.g. `7.2-php8.4-apache`), then redeploy. WordPress updates its core files
  itself as well; the image tag matters for PHP and for new installs.
- `SPRW_WP_CLI_IMAGE` default `wordpress:cli-3.0.1-php8.3` (used only by import.sh).
- `SPRW_WP_DB_IMAGE` default `mariadb:11.4.14` (LTS). `MARIADB_AUTO_UPGRADE=1` upgrades an
  existing data directory of an older MariaDB on start.

## Options
| Variable | Values | Meaning |
|---|---|---|
| `LETSENCRYPT_METHOD` | `acme` / `dns01` / `http01` | Traefik resolver `letsencrypt` / `letsencrypt-dns` / `letsencrypt-http`. Use `http01` for foreign domains whose DNS is not at the server's DNS-01 provider (HTTP-01 on port 80, one certificate per host). |
| `EXTERNAL_ACCESS` | `true` / `false` | `false`: Traefik answers only clients from `SPRW_WP_IPALLOW_RANGES` (per-stack ipallowlist middleware, no shared file middleware). |
| `ALIAS_DOMAINS` | `none` or `a.example,b.example` | Extra host names, each permanently redirected (301) to `https://APPDOMAIN` with its own certificate. `pre-deploy.sh` writes the routers to `<TRAEFIK_DYNAMIC_DIR>/app-<stack>-aliases.yml`. |
| `HTTP_REDIRECT` | `true` / `false` | HTTP->HTTPS is done globally by Traefik; no extra router either way. |
| `WP_CONFIG_EXTRA` | `none` or PHP code | Extra wp-config.php code (`WORDPRESS_CONFIG_EXTRA`). |
| `PHP_MEMORY_LIMIT`, `PHP_UPLOAD_MAX` | e.g. `256M`, `64M` | Written by install.sh to `<data>/php/zz-app.ini`. |
| `TABLE_PREFIX` | e.g. `wp_` | Must match the tables of an imported dump. |

## Moving an existing site
1. On the old server: `mysqldump --single-transaction --default-character-set=utf8mb4 <db> | gzip > site.sql.gz`
   (no `--databases`), and `tar -czf wp-content.tar.gz -C <docroot> wp-content`.
2. `app.sh wordpress add <customer> <domain> --var LETSENCRYPT_METHOD=http01 [--var ALIAS_DOMAINS=...]`
   (same table prefix as the old site).
3. Copy both files to the new host and run
   `bash /opt/docker/_apps_/generated/<stack>/import.sh site.sql.gz wp-content.tar.gz [old-url]`.
   Give `old-url` only if the address changes (then WP-CLI search-replace runs).
4. Test before switching DNS, e.g. `curl -k --resolve <domain>:443:<new-ip> https://<domain>/`
   (Traefik uses its default certificate until DNS points to the new host and HTTP-01 succeeds).
5. Old `wp-config.php` defines are not imported: add needed ones to `SPRW_WP_CONFIG_EXTRA`.

No passwords are printed by install.sh or import.sh; they stay in the persistent config.
