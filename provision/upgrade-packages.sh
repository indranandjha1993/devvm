#!/usr/bin/env bash
# Upgrade one apt-managed stack to the newest packages in the VM's Ubuntu
# release. Stays within the installed major version (PostgreSQL 17.x -> 17.y);
# moving to a new major is a manual migration — see docs/upgrading.md.
#
#   upgrade-packages.sh <mysql|postgres|redis|php|python|nginx|docker>
#
# apt restarts the service being upgraded. Data directories are not touched.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

group="${1:-}"
case "$group" in
    mysql)    patterns=('mysql-server*' 'mysql-client*' 'mysql-common') ;;
    postgres) patterns=('postgresql*') ;;
    redis)    patterns=('redis*') ;;
    php)      patterns=('php*') ;;
    python)   patterns=('python3' 'python3-venv' 'python3-dev' 'python3-pip' 'python3-full' 'python3.*') ;;
    nginx)    patterns=('nginx*') ;;
    docker)   patterns=('docker-ce*' 'containerd.io' 'docker-compose-plugin' 'docker-buildx-plugin') ;;
    *) echo "Usage: upgrade-packages.sh <mysql|postgres|redis|php|python|nginx|docker>" >&2; exit 1 ;;
esac

# Only packages that are installed right now — never pulls in a new major.
mapfile -t pkgs < <(dpkg-query -W -f='${db:Status-Abbrev} ${Package}\n' "${patterns[@]}" 2>/dev/null | awk '$1 == "ii" { print $2 }' | sort -u)
[ "${#pkgs[@]}" -gt 0 ] || { echo "No installed packages match '$group'."; exit 0; }

echo "==> Upgrading $group packages..."
apt_get update -qq

mapfile -t pending < <(apt list --upgradable 2>/dev/null | cut -d/ -f1 | grep -Fxf <(printf '%s\n' "${pkgs[@]}") || true)
if [ "${#pending[@]}" -eq 0 ]; then
    echo "$group: already at the newest packaged version."
    exit 0
fi

echo "Will upgrade:"
for p in "${pending[@]}"; do
    printf '  %-34s %s -> %s\n' "$p" \
        "$(dpkg-query -W -f='${Version}' "$p")" \
        "$(apt-cache policy "$p" | awk '/Candidate:/ { print $2 }')"
done

apt_get install -y --only-upgrade "${pending[@]}"
echo "==> $group packages upgraded."
