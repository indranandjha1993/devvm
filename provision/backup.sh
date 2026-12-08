#!/usr/bin/env bash
# Dump the databases to a timestamped folder.
#
#   backup.sh [all|mysql|postgres|redis] [dest-dir]
#
# Default destination is /var/backups/devvm inside the VM; the newest
# DEVVM_BACKUP_KEEP (5) backups there are kept. A destination under your Mac
# home (OrbStack mounts it at the same path) survives `devvm destroy`.
#
# MinIO objects are not dumped: they are plain files under /var/lib/minio/data
# and no upgrade path touches them. The minio and mc binaries are copied once,
# because upstream no longer publishes them.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

what="${1:-all}"
dest="${2:-/var/backups/devvm}"
keep="${DEVVM_BACKUP_KEEP:-5}"
out="$dest/$(date +%Y%m%d-%H%M%S)"

case "$what" in all|mysql|postgres|redis) ;; *) echo "Usage: backup.sh [all|mysql|postgres|redis] [dest-dir]" >&2; exit 1 ;; esac

umask 077
mkdir -p "$out"
echo "==> Backing up ($what) to $out"

backup_mysql() {
    systemctl is-active --quiet mysql || { echo "  mysql: not running, skipped"; return 0; }
    mysqldump -u root --all-databases --single-transaction --routines --events --triggers \
        | gzip > "$out/mysql-all.sql.gz"
    gzip -t "$out/mysql-all.sql.gz"
    echo "  mysql:    $(du -h "$out/mysql-all.sql.gz" | cut -f1)  mysql-all.sql.gz"
}

backup_postgres() {
    systemctl is-active --quiet postgresql || { echo "  postgres: not running, skipped"; return 0; }
    sudo -u postgres pg_dumpall | gzip > "$out/postgres-all.sql.gz"
    gzip -t "$out/postgres-all.sql.gz"
    echo "  postgres: $(du -h "$out/postgres-all.sql.gz" | cut -f1)  postgres-all.sql.gz"
}

backup_redis() {
    systemctl is-active --quiet redis-server || { echo "  redis: not running, skipped"; return 0; }
    local pass=""
    pass="$(python3 -c "import json; print(json.load(open('$DEVVM_ROOT/config/credentials.json')).get('redis',{}).get('pass',''))" 2>/dev/null || true)"
    [ -n "$pass" ] && export REDISCLI_AUTH="$pass"
    if redis-cli --rdb "$out/redis.rdb" >/dev/null 2>&1 && [ -s "$out/redis.rdb" ]; then
        echo "  redis:    $(du -h "$out/redis.rdb" | cut -f1)  redis.rdb"
    else
        rm -f "$out/redis.rdb"
        echo "  redis: dump failed, skipped"
    fi
}

case "$what" in
    all)      backup_mysql; backup_postgres; backup_redis ;;
    mysql)    backup_mysql ;;
    postgres) backup_postgres ;;
    redis)    backup_redis ;;
esac

# One-time copy of binaries that can no longer be downloaded.
if [ "$dest" = "/var/backups/devvm" ]; then
    mkdir -p "$dest/bin"
    for b in minio mc; do
        [ -x "/usr/local/bin/$b" ] && [ ! -f "$dest/bin/$b" ] && cp -p "/usr/local/bin/$b" "$dest/bin/$b"
    done
fi

cat > "$out/RESTORE.txt" <<'TXT'
Restore (run inside the VM: devvm ssh)

  MySQL:      gunzip -c mysql-all.sql.gz | sudo mysql -u root
  PostgreSQL: gunzip -c postgres-all.sql.gz | sudo -u postgres psql -f - postgres
  Redis:      sudo systemctl stop redis-server
              sudo cp redis.rdb /var/lib/redis/dump.rdb && sudo chown redis:redis /var/lib/redis/dump.rdb
              sudo systemctl start redis-server
TXT

# Prune old backups (timestamped dirs only).
if [ "$keep" -gt 0 ] 2>/dev/null; then
    find "$dest" -mindepth 1 -maxdepth 1 -type d -name '20*' | sort -r | tail -n "+$((keep + 1))" | while read -r old; do
        rm -rf "$old"
    done
fi

echo "==> Backup complete: $out"
