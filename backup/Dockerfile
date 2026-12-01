# Backup runner image for the host app "backup": restic + docker CLI (talks only to
# the filtered socket proxy) + yq/jq for the backup specs. Multi-arch (arm64, amd64).
# Built on the host by pre-deploy.sh; no secrets are baked into the image.
FROM alpine:3.24.4

ARG RESTIC_VERSION=0.20.0
# SHA256 of restic_<version>_linux_<arch>.bz2 from the official release SHA256SUMS.
ARG RESTIC_SHA256_ARM64=1188daded239bccb5952a01d2ad33e77a0d3dc34f9d9fc1e7fdda618d44938ef
ARG RESTIC_SHA256_AMD64=0ccd9fa7885074a24603b051e01bf9bd8b5e45d6a1791e9d9887e9e9372107f7
ARG TARGETARCH

RUN apk add --no-cache bash ca-certificates tzdata curl jq yq-go docker-cli util-linux coreutils diffutils \
 && arch="${TARGETARCH:-$(uname -m)}" \
 && case "$arch" in \
      arm64|aarch64) arch=arm64; sum="$RESTIC_SHA256_ARM64" ;; \
      amd64|x86_64)  arch=amd64; sum="$RESTIC_SHA256_AMD64" ;; \
      *) echo "unsupported architecture: $arch" >&2; exit 1 ;; \
    esac \
 && curl -fsSL -o /tmp/restic.bz2 "https://github.com/restic/restic/releases/download/v${RESTIC_VERSION}/restic_${RESTIC_VERSION}_linux_${arch}.bz2" \
 && echo "${sum}  /tmp/restic.bz2" | sha256sum -c - \
 && bunzip2 -c /tmp/restic.bz2 > /usr/local/bin/restic \
 && chmod 755 /usr/local/bin/restic \
 && rm -f /tmp/restic.bz2 \
 && restic version

COPY backupctl /usr/local/bin/backupctl
RUN chmod 755 /usr/local/bin/backupctl

ENTRYPOINT ["/usr/local/bin/backupctl"]
CMD ["idle"]
