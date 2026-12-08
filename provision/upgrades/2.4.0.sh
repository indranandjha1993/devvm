#!/usr/bin/env bash
# Delta upgrade: 2.3.1 -> 2.4.0
# Versions move into provision/versions.env. Nothing is upgraded or restarted
# here except the observability containers, which are recreated on the pinned
# image tags (named volumes, and so all Grafana/Prometheus/Loki data, are kept).
# Idempotent.
set -euo pipefail
. /opt/dev-vm/provision/lib.sh

echo "==> Applying 2.4.0 upgrades..."

# Adminer predates version tracking. 4.8.1 is the only version devvm shipped.
if [ -s /opt/adminer/index.php ] && [ ! -f /opt/adminer/.version ]; then
    echo "4.8.1" > /opt/adminer/.version
fi

# Earlier versions left /opt/dev-vm world-writable.
chmod 755 /opt/dev-vm
chown -R root:root /opt/dev-vm/provision /opt/dev-vm/observability /opt/dev-vm/systemd 2>/dev/null || true

# Keep a copy of binaries upstream no longer publishes.
mkdir -p /var/backups/devvm/bin
chmod 700 /var/backups/devvm
for b in minio mc; do
    if [ -x "/usr/local/bin/$b" ] && [ ! -f "/var/backups/devvm/bin/$b" ]; then
        cp -p "/usr/local/bin/$b" "/var/backups/devvm/bin/$b"
    fi
done

# Observability on pinned tags instead of :latest.
bash /opt/dev-vm/provision/install-observability.sh

echo "==> 2.4.0 upgrade complete."
