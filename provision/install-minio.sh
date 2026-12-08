#!/usr/bin/env bash
# Install MinIO (server) and mc (client) as a native systemd service.
#
# MinIO upstream archived the project and withdrew its binary downloads, so a
# missing or out-of-date binary is built from source at the tag pinned in
# versions.env. A binary already at the pinned release is never touched, and
# the data directory is never touched at all.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

echo "=== MinIO ==="

MINIO_USER="${MINIO_USER:-minio-user}"
MINIO_GROUP="${MINIO_GROUP:-minio-user}"
MINIO_HOME="${MINIO_HOME:-/var/lib/minio}"
MINIO_DATA="${MINIO_DATA:-${MINIO_HOME}/data}"
MINIO_BIN="/usr/local/bin/minio"
MC_BIN="/usr/local/bin/mc"

CRED_FILE="$DEVVM_ROOT/config/credentials.json"
ROOT_USER="dev"
ROOT_PASS="devdevdev"
if [ -f "${CRED_FILE}" ]; then
    ROOT_USER=$(python3 -c "import json; print(json.load(open('${CRED_FILE}')).get('minio',{}).get('user','dev'))" 2>/dev/null || echo dev)
    ROOT_PASS=$(python3 -c "import json; print(json.load(open('${CRED_FILE}')).get('minio',{}).get('pass','devdevdev'))" 2>/dev/null || echo devdevdev)
fi

# Release a binary reports, or the one recorded when we built it.
release_of() {
    local bin="$1" rel=""
    [ -x "$bin" ] || return 0
    rel="$("$bin" --version 2>/dev/null | grep -o 'RELEASE\.[0-9TZ-]*' | head -1 || true)"
    [ -z "$rel" ] && rel="$(cat "$bin.release" 2>/dev/null || true)"
    echo "$rel"
}

# build_from_source <repo> <tag> <dest>
build_from_source() {
    local repo="$1" tag="$2" dest="$3"
    local go=/usr/local/go/bin/go
    [ -x "$go" ] || { echo "ERROR: Go is required to build $repo (run install-languages.sh go)"; return 1; }

    local work
    work="$(mktemp -d /var/tmp/devvm-build.XXXXXX)"
    echo "--- Building $repo $tag from source (takes a few minutes) ---"
    (
        set -e
        export HOME="$work" GOPATH="$work/gopath" GOCACHE="$work/gocache" GOTOOLCHAIN=auto CGO_ENABLED=0
        export PATH="/usr/local/go/bin:$PATH"
        git clone --quiet --depth 1 --branch "$tag" "https://github.com/minio/$repo.git" "$work/src" 2>/dev/null
        cd "$work/src"
        # RELEASE.2025-09-07T16-13-09Z -> 2025-09-07T16:13:09Z, the form gen-ldflags expects
        stamp="${tag#RELEASE.}"
        stamp="${stamp%%T*}T$(echo "${stamp#*T}" | tr '-' ':')"
        ldflags="$(MINIO_RELEASE=RELEASE "$go" run buildscripts/gen-ldflags.go "$stamp")"
        "$go" build -trimpath -tags kqueue -ldflags "$ldflags" -o "$work/out" .
    )
    local rc=$?
    if [ "$rc" -eq 0 ] && [ -s "$work/out" ]; then
        install -m 755 "$work/out" "$dest.new"
        mv "$dest.new" "$dest"
        echo "$tag" > "$dest.release"
    else
        rc=1
    fi
    chmod -R u+w "$work" 2>/dev/null || true
    rm -rf "$work"
    return "$rc"
}

# --- System user and data dir ---
if ! id "${MINIO_USER}" &>/dev/null; then
    groupadd -r "${MINIO_GROUP}" 2>/dev/null || true
    useradd -r -g "${MINIO_GROUP}" -s /sbin/nologin -d "${MINIO_HOME}" -M "${MINIO_USER}"
    echo "Created system user ${MINIO_USER}"
fi
if [ ! -d "${MINIO_DATA}" ]; then
    mkdir -p "${MINIO_DATA}"
    chown -R "${MINIO_USER}:${MINIO_GROUP}" "${MINIO_HOME}"
    chmod 750 "${MINIO_HOME}"
fi

# --- Binaries ---
restart_needed=0
if [ "$(release_of "$MINIO_BIN")" != "$MINIO_RELEASE" ]; then
    if build_from_source minio "$MINIO_RELEASE" "$MINIO_BIN"; then
        restart_needed=1
    elif [ -x "$MINIO_BIN" ]; then
        echo "WARN: could not build minio $MINIO_RELEASE — keeping $(release_of "$MINIO_BIN")"
    else
        echo "ERROR: could not build minio $MINIO_RELEASE and none is installed"
        exit 1
    fi
fi
echo "minio: $(release_of "$MINIO_BIN")"

if [ "$(release_of "$MC_BIN")" != "$MC_RELEASE" ]; then
    build_from_source mc "$MC_RELEASE" "$MC_BIN" \
        || echo "WARN: could not build mc $MC_RELEASE — 'devvm db minio' needs it"
fi
[ -x "$MC_BIN" ] && echo "mc: $(release_of "$MC_BIN")"

# --- Env file: rewritten from credentials.json, restart only if it changed ---
umask 027
cat > /etc/default/minio.new <<ENVEOF
# Managed by devvm. To change credentials, use 'devvm creds set minio --pass <new>'.
MINIO_ROOT_USER="${ROOT_USER}"
MINIO_ROOT_PASSWORD="${ROOT_PASS}"
MINIO_VOLUMES="${MINIO_DATA}"
MINIO_OPTS="--address :9000 --console-address :9001"
MINIO_PROMETHEUS_AUTH_TYPE=public
MINIO_BROWSER_REDIRECT_URL=http://$(hostname).orb.local:9001
ENVEOF
umask 022
if cmp -s /etc/default/minio.new /etc/default/minio; then
    rm -f /etc/default/minio.new
else
    mv /etc/default/minio.new /etc/default/minio
    restart_needed=1
fi
chmod 640 /etc/default/minio
chown root:"${MINIO_GROUP}" /etc/default/minio

# --- systemd unit ---
if ! cmp -s "$DEVVM_ROOT/systemd/minio.service" /etc/systemd/system/minio.service; then
    cp "$DEVVM_ROOT/systemd/minio.service" /etc/systemd/system/minio.service
    systemctl daemon-reload
    restart_needed=1
fi

systemctl enable minio >/dev/null 2>&1 || true
if systemctl is-active --quiet minio; then
    [ "$restart_needed" = "1" ] && systemctl restart minio
else
    systemctl start minio
fi

# --- Wait for ready, then make sure the default bucket exists ---
ready=0
for _ in $(seq 1 15); do
    if curl -fs http://127.0.0.1:9000/minio/health/live &>/dev/null; then
        ready=1; break
    fi
    sleep 1
done

if [ "${ready}" = "1" ]; then
    if [ -x "$MC_BIN" ]; then
        # MC_HOST inline: avoids writing any user's ~/.mc/config.json
        MC_HOST_local="http://${ROOT_USER}:${ROOT_PASS}@127.0.0.1:9000" \
            "${MC_BIN}" mb --ignore-existing local/dev >/dev/null 2>&1 || true
    fi
    echo "MinIO ready — API :9000, console :9001, user ${ROOT_USER}"
else
    echo "WARN: MinIO started but health check timed out — check 'journalctl -u minio'"
fi
