#!/usr/bin/env bash
# Print pinned (versions.env) vs installed for everything devvm manages.
# Exit status is 0 even with drift; this is a report, not a check.
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

if [ -t 1 ] || [ "${DEVVM_COLOR:-0}" = "1" ]; then
    G=$'\033[0;32m'; Y=$'\033[1;33m'; R=$'\033[0;31m'; B=$'\033[1m'; D=$'\033[2m'; N=$'\033[0m'
else
    G=''; Y=''; R=''; B=''; D=''; N=''
fi

section() { printf '\n%s%s%s\n' "$B" "$1" "$N"; printf '  %s%-20s %-30s %-30s%s\n' "$D" "COMPONENT" "PINNED" "INSTALLED" "$N"; }

# row <name> <pinned> <installed>
# A pin of "(apt)" or "(stable)" is a moving target: shown, never flagged.
row() {
    local name="$1" pinned="$2" installed="${3:-}" mark
    if [ -z "$installed" ]; then
        mark="${R}✗${N}"; installed="not installed"; DRIFT=1
    elif [[ "$pinned" == "("* ]] || [ "$pinned" = "$installed" ] || [[ "$installed" == "$pinned".* ]]; then
        mark="${G}●${N}"
    else
        mark="${Y}▲${N}"; DRIFT=1
    fi
    printf '  %b %-18s %-30s %-30s\n' "$mark" "$name" "$pinned" "$installed"
}
DRIFT=0

apt_ver() { dpkg-query -W -f='${Version}' "$1" 2>/dev/null | sed 's/-.*//; s/^[0-9]*://'; }
image_of() { docker inspect -f '{{.Config.Image}}' "$1" 2>/dev/null | sed 's/.*://'; }

printf '\n%sSystem%s\n' "$B" "$N"
ubuntu="$(. /etc/os-release && echo "$VERSION_ID ($VERSION_CODENAME)")"
if [[ "$ubuntu" == *"($UBUNTU_RELEASE)" ]]; then
    printf '  %b %-18s %s\n' "${G}●${N}" ubuntu "$ubuntu"
else
    printf '  %b %-18s %s  %s\n' "${D}●${N}" ubuntu "$ubuntu" "${D}new VMs are created on $UBUNTU_RELEASE; see docs/upgrading.md${N}"
fi

section "Languages"
row node   "$NODE_VERSION"   "$(readlink -f /usr/local/share/fnm/aliases/default 2>/dev/null | grep -o 'v[0-9][0-9.]*' | head -1 | tr -d v)"
row go     "$GO_VERSION"     "$(/usr/local/go/bin/go env GOVERSION 2>/dev/null | sed 's/^go//')"
row java   "$JAVA_VERSION"   "$(java --version 2>/dev/null | awk 'NR==1 { print $2 }')"
rust_installed="$(as_user '. "$HOME/.cargo/env" 2>/dev/null; rustc --version 2>/dev/null' | awk '{ print $2 }')"
if [ "$RUST_TOOLCHAIN" = "stable" ]; then
    row rust "(stable)" "$rust_installed"
else
    row rust "$RUST_TOOLCHAIN" "$rust_installed"
fi
row python "(apt)" "$(python3 --version 2>/dev/null | awk '{ print $2 }')"
row php    "(apt)" "$(php -r 'echo PHP_VERSION;' 2>/dev/null)"

section "Databases & services"
row mysql    "(apt)" "$(mysql --version 2>/dev/null | awk '{ print $3 }' | sed 's/-.*//')"
row postgres "(apt)" "$(psql --version 2>/dev/null | awk '{ print $3 }')"
row redis    "(apt)" "$(redis-server --version 2>/dev/null | grep -o 'v=[0-9.]*' | cut -d= -f2)"
row nginx    "(apt)" "$(nginx -v 2>&1 | grep -o '[0-9][0-9.]*' | head -1)"
row docker   "(apt)" "$(docker --version 2>/dev/null | grep -o '[0-9][0-9.]*' | head -1)"
minio_rel="$(/usr/local/bin/minio --version 2>/dev/null | grep -o 'RELEASE\.[0-9TZ-]*' | head -1)"
[ -z "$minio_rel" ] && minio_rel="$(cat /usr/local/bin/minio.release 2>/dev/null)"
mc_rel="$(/usr/local/bin/mc --version 2>/dev/null | grep -o 'RELEASE\.[0-9TZ-]*' | head -1)"
[ -z "$mc_rel" ] && mc_rel="$(cat /usr/local/bin/mc.release 2>/dev/null)"
row minio   "$MINIO_RELEASE" "$minio_rel"
row mc      "$MC_RELEASE"    "$mc_rel"
row adminer "$ADMINER_VERSION" "$(cat /opt/adminer/.version 2>/dev/null)"

section "Observability"
row prometheus "$PROMETHEUS_TAG" "$(image_of prometheus)"
row grafana    "$GRAFANA_TAG"    "$(image_of grafana)"
row loki       "$LOKI_TAG"       "$(image_of loki)"
row promtail   "$PROMTAIL_TAG"   "$(image_of promtail)"
row tempo      "$TEMPO_TAG"      "$(image_of tempo)"
row cadvisor   "$CADVISOR_TAG"   "$(image_of cadvisor)"

section "Exporters & tools"
exp_ver() { "$1" --version 2>&1 | grep -o '[0-9]\+\.[0-9]\+\.[0-9]\+' | head -1; }
row node_exporter     "$NODE_EXPORTER_VERSION"     "$(exp_ver node_exporter)"
row mysqld_exporter   "$MYSQLD_EXPORTER_VERSION"   "$(exp_ver mysqld_exporter)"
row postgres_exporter "$POSTGRES_EXPORTER_VERSION" "$(exp_ver postgres_exporter)"
row redis_exporter    "$REDIS_EXPORTER_VERSION"    "$(exp_ver redis_exporter)"
row dive              "$DIVE_VERSION"              "$(dive --version 2>/dev/null | awk '{ print $2 }')"
row ctop              "$CTOP_VERSION"              "$(ctop -v 2>/dev/null | grep -o '[0-9]\+\.[0-9]\+\.[0-9]\+' | head -1)"

echo ""
if [ "$DRIFT" = "1" ]; then
    echo "  ${Y}▲${N}/${R}✗${N} differs from the pin — run 'devvm upgrade <component>' to apply versions.env"
else
    echo "  Everything matches versions.env."
fi
[ -f "$DEVVM_VERSIONS_LOCAL" ] && echo "  ${D}Overrides active: ~/.config/devvm/versions.env on the Mac${N}"
exit 0
