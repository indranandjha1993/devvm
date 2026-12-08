#!/usr/bin/env bash
# Shared setup for provision scripts. Source it; do not execute.
#
#   . "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
#
# Gives every script the pinned versions, the VM's human user and a few helpers.

DEVVM_ROOT="${DEVVM_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
DEVVM_VERSIONS="$DEVVM_ROOT/provision/versions.env"
DEVVM_VERSIONS_LOCAL="$DEVVM_ROOT/config/versions.local.env"

set -a
# shellcheck source=provision/versions.env
. "$DEVVM_VERSIONS"
# shellcheck disable=SC1090
[ -f "$DEVVM_VERSIONS_LOCAL" ] && . "$DEVVM_VERSIONS_LOCAL"
set +a

# Exported: these are read by the scripts that source this file.
export DEVVM_ARCH
DEVVM_ARCH="$(dpkg --print-architecture)"

# The login user OrbStack mirrors from the Mac (first regular account).
_devvm_user() {
    if [ -n "${SUDO_USER:-}" ] && [ "$SUDO_USER" != "root" ]; then
        echo "$SUDO_USER"
        return
    fi
    getent passwd | awk -F: '$3 >= 500 && $3 < 60000 && $6 ~ /^\/home\// && !seen++ { print $1 }'
}
export DEVVM_USER
DEVVM_USER="$(_devvm_user)"

# apt without prompts, and without needrestart bouncing unrelated services
# (postgres, minio, ...) when a shared library changes.
apt_get() {
    DEBIAN_FRONTEND=noninteractive NEEDRESTART_SUSPEND=1 NEEDRESTART_MODE=l apt-get "$@"
}

# says <text> <command...> — true when the command's output contains text.
# (Not `cmd | grep -q`: under pipefail that can fail spuriously on SIGPIPE.)
says() {
    local needle="$1" out
    shift
    out="$("$@" 2>&1 || true)"
    [[ "$out" == *"$needle"* ]]
}

# fetch <url> <dest>
fetch() {
    curl -fsSL --retry 3 -o "$2" "$1"
}

# Run a command as the VM's login user with a login-ish PATH.
as_user() {
    sudo -u "$DEVVM_USER" -H bash -c "$1"
}

# docker compose for the observability stack, with image tags from versions.env.
obs_compose() {
    local args=(--env-file "$DEVVM_VERSIONS")
    [ -f "$DEVVM_VERSIONS_LOCAL" ] && args+=(--env-file "$DEVVM_VERSIONS_LOCAL")
    docker compose "${args[@]}" -f "$DEVVM_ROOT/observability/docker-compose.yml" "$@"
}
