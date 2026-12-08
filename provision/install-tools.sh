#!/usr/bin/env bash
# Small CLI tools, pinned in versions.env.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

echo "==> Installing tools..."

# --- dive (Docker image explorer) ---
if ! says "$DIVE_VERSION" dive --version; then
    echo "--- dive ${DIVE_VERSION} ---"
    if fetch "https://github.com/wagoodman/dive/releases/download/v${DIVE_VERSION}/dive_${DIVE_VERSION}_linux_${DEVVM_ARCH}.deb" /tmp/dive.deb \
        && dpkg -i /tmp/dive.deb >/dev/null 2>&1; then
        echo "dive: ${DIVE_VERSION}"
    else
        echo "WARN: dive install failed"
    fi
    rm -f /tmp/dive.deb
fi

# --- ctop (container top) ---
if ! says "$CTOP_VERSION" ctop -v; then
    echo "--- ctop ${CTOP_VERSION} ---"
    if fetch "https://github.com/bcicen/ctop/releases/download/v${CTOP_VERSION}/ctop-${CTOP_VERSION}-linux-${DEVVM_ARCH}" /usr/local/bin/ctop.new; then
        chmod +x /usr/local/bin/ctop.new
        mv /usr/local/bin/ctop.new /usr/local/bin/ctop
        echo "ctop: ${CTOP_VERSION}"
    else
        rm -f /usr/local/bin/ctop.new
        echo "WARN: ctop install failed"
    fi
fi

echo "==> Tools installed."
