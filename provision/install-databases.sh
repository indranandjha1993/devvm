#!/usr/bin/env bash
# Configure MySQL, PostgreSQL and Redis (installed by cloud-init from apt) for
# dev use, then Adminer and MinIO.
#
# Safe on a live VM: a service is restarted only when this script actually
# changed its config, and existing users, databases and data are never dropped.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

echo "==> Configuring databases..."

# --- MySQL ---
echo "--- MySQL ---"
systemctl start mysql || true
MYSQL_CNF="/etc/mysql/mysql.conf.d/mysqld.cnf"
if [ -f "$MYSQL_CNF" ] && grep -q "^bind-address" "$MYSQL_CNF" \
    && ! grep -Eq "^bind-address[[:space:]]*=[[:space:]]*0\.0\.0\.0" "$MYSQL_CNF"; then
    sed -i 's/^bind-address.*/bind-address = 0.0.0.0/' "$MYSQL_CNF"
    systemctl restart mysql || true
fi

mysql -u root << 'MYSQL_EOF' 2>/dev/null || true
CREATE DATABASE IF NOT EXISTS devdb;
CREATE USER IF NOT EXISTS 'dev'@'%' IDENTIFIED BY 'dev';
GRANT ALL PRIVILEGES ON *.* TO 'dev'@'%' WITH GRANT OPTION;
FLUSH PRIVILEGES;
MYSQL_EOF
echo "MySQL: $(mysql --version | awk '{ print $3 }' | cut -d- -f1) on :3306 (dev/dev)"

# --- PostgreSQL ---
echo "--- PostgreSQL ---"
systemctl start postgresql || true
PG_VERSION="$(ls /etc/postgresql/ 2>/dev/null | sort -V | tail -1)"
PG_CONF="/etc/postgresql/${PG_VERSION}/main"
pg_changed=0

if [ -f "${PG_CONF}/postgresql.conf" ] && grep -q "^#listen_addresses = 'localhost'" "${PG_CONF}/postgresql.conf"; then
    sed -i "s/^#listen_addresses = 'localhost'/listen_addresses = '*'/" "${PG_CONF}/postgresql.conf"
    pg_changed=1
fi
if [ -f "${PG_CONF}/pg_hba.conf" ] && ! grep -Eq "^host[[:space:]]+all[[:space:]]+all[[:space:]]+0\.0\.0\.0/0" "${PG_CONF}/pg_hba.conf"; then
    echo "host all all 0.0.0.0/0 md5" >> "${PG_CONF}/pg_hba.conf"
    pg_changed=1
fi
[ "$pg_changed" = "1" ] && { systemctl restart postgresql || true; }

sudo -u postgres psql -c "CREATE USER dev WITH PASSWORD 'dev' SUPERUSER;" 2>/dev/null || true
sudo -u postgres psql -c "CREATE DATABASE devdb OWNER dev;" 2>/dev/null || true
echo "PostgreSQL: ${PG_VERSION} on :5432 (dev/dev, db: devdb)"

# --- Redis ---
echo "--- Redis ---"
REDIS_CONF="/etc/redis/redis.conf"
if [ -f "$REDIS_CONF" ] && { grep -q "^bind 127.0.0.1" "$REDIS_CONF" || grep -q "^protected-mode yes" "$REDIS_CONF"; }; then
    sed -i 's/^bind 127.0.0.1.*/bind 0.0.0.0/' "$REDIS_CONF"
    sed -i 's/^protected-mode yes/protected-mode no/' "$REDIS_CONF"
    systemctl restart redis-server || true
fi
systemctl start redis-server || true
echo "Redis: on :6379"

bash "$DEVVM_ROOT/provision/install-adminer.sh"
bash "$DEVVM_ROOT/provision/install-minio.sh"

echo "==> All databases configured."
