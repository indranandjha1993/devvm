#!/usr/bin/env bash
# Install or upgrade the Prometheus exporters to the versions in versions.env.
# An exporter already at its pinned version is not downloaded or restarted.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

echo "=== Prometheus exporters ==="

# install_exporter <binary> <version> <url> <path-inside-tarball> <systemd-unit>
install_exporter() {
    local bin="$1" version="$2" url="$3" inner="$4" unit="$5"
    local dest="/usr/local/bin/$bin" changed=0

    if ! { [ -x "$dest" ] && says "$version" "$dest" --version; }; then
        echo "--- $bin -> $version ---"
        local tmp
        tmp="$(mktemp -d)"
        fetch "$url" "$tmp/pkg.tar.gz"
        tar -C "$tmp" -xzf "$tmp/pkg.tar.gz"
        install -m 755 "$tmp/$inner" "$dest.new"
        mv "$dest.new" "$dest"
        rm -rf "$tmp"
        changed=1
    fi

    cp "$DEVVM_ROOT/systemd/$unit.service" "/etc/systemd/system/$unit.service"
    systemctl daemon-reload
    systemctl enable "$unit" >/dev/null 2>&1 || true
    if [ "$changed" = "1" ]; then
        systemctl restart "$unit"
    else
        systemctl start "$unit"
    fi
    echo "$bin: $version"
}

A="$DEVVM_ARCH"

# node_exporter — :9100
v="$NODE_EXPORTER_VERSION"
install_exporter node_exporter "$v" \
    "https://github.com/prometheus/node_exporter/releases/download/v${v}/node_exporter-${v}.linux-${A}.tar.gz" \
    "node_exporter-${v}.linux-${A}/node_exporter" node-exporter

# mysqld_exporter — :9104, needs a monitoring user
mysql -e "CREATE USER IF NOT EXISTS 'exporter'@'localhost' IDENTIFIED BY 'exporter';
          GRANT PROCESS, REPLICATION CLIENT, SELECT ON *.* TO 'exporter'@'localhost';
          FLUSH PRIVILEGES;"
if [ ! -f /etc/.mysqld_exporter.cnf ]; then
    cat > /etc/.mysqld_exporter.cnf <<'CNFEOF'
[client]
user=exporter
password=exporter
CNFEOF
    chmod 600 /etc/.mysqld_exporter.cnf
fi
v="$MYSQLD_EXPORTER_VERSION"
install_exporter mysqld_exporter "$v" \
    "https://github.com/prometheus/mysqld_exporter/releases/download/v${v}/mysqld_exporter-${v}.linux-${A}.tar.gz" \
    "mysqld_exporter-${v}.linux-${A}/mysqld_exporter" mysqld-exporter

# postgres_exporter — :9187. The DSN follows `devvm creds set postgres`, so an
# existing file is kept.
if [ ! -f /etc/default/postgres_exporter ]; then
    cat > /etc/default/postgres_exporter <<'ENVEOF'
DATA_SOURCE_NAME="postgresql://dev:dev@localhost:5432/devdb?sslmode=disable"
ENVEOF
    chmod 600 /etc/default/postgres_exporter
fi
v="$POSTGRES_EXPORTER_VERSION"
install_exporter postgres_exporter "$v" \
    "https://github.com/prometheus-community/postgres_exporter/releases/download/v${v}/postgres_exporter-${v}.linux-${A}.tar.gz" \
    "postgres_exporter-${v}.linux-${A}/postgres_exporter" postgres-exporter

# redis_exporter — :9121
v="$REDIS_EXPORTER_VERSION"
install_exporter redis_exporter "$v" \
    "https://github.com/oliver006/redis_exporter/releases/download/v${v}/redis_exporter-v${v}.linux-${A}.tar.gz" \
    "redis_exporter-v${v}.linux-${A}/redis_exporter" redis-exporter

echo "=== Exporters done (cAdvisor runs in the observability compose stack) ==="
