#!/usr/bin/env bash
# Install or upgrade Adminer to ADMINER_VERSION (versions.env).
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

echo "--- Adminer ${ADMINER_VERSION} ---"
mkdir -p /opt/adminer
current="$(cat /opt/adminer/.version 2>/dev/null || true)"
if [ ! -s /opt/adminer/index.php ] || [ "$current" != "$ADMINER_VERSION" ]; then
    fetch "https://github.com/vrana/adminer/releases/download/v${ADMINER_VERSION}/adminer-${ADMINER_VERSION}.php" \
        /opt/adminer/index.php.new
    mv /opt/adminer/index.php.new /opt/adminer/index.php
    echo "$ADMINER_VERSION" > /opt/adminer/.version
    systemctl try-restart adminer 2>/dev/null || true
fi
echo "Adminer: ${ADMINER_VERSION} at /opt/adminer (:8080)"
