#!/usr/bin/env bash
# Install or upgrade language stacks to the versions pinned in versions.env.
#
#   install-languages.sh              all languages
#   install-languages.sh go node      only these
#
# Idempotent: a language already at its pinned version is left alone.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

FNM_DIR="/usr/local/share/fnm"

install_node() {
    echo "--- Node.js ${NODE_VERSION} (fnm) ---"
    if ! command -v fnm &>/dev/null; then
        curl -fsSL https://fnm.vercel.app/install | bash -s -- --install-dir /usr/local/bin --skip-shell
    fi

    cat > /etc/profile.d/fnm.sh << 'FNMEOF'
export FNM_DIR="/usr/local/share/fnm"
eval "$(fnm env --shell bash)"
FNMEOF

    export FNM_DIR
    mkdir -p "$FNM_DIR"
    export PATH="/usr/local/bin:$PATH"
    eval "$(fnm env --shell bash)"

    # "22" is satisfied by any installed 22.x; "22.22.2" only by that release.
    local installed pattern="v${NODE_VERSION//./\\.}(\\.|[[:space:]]|\$)"
    installed="$(fnm list)"
    if ! [[ "$installed" =~ $pattern ]]; then
        fnm install "$NODE_VERSION"
    fi
    fnm default "$NODE_VERSION"
    fnm use default

    # Global tools live per Node version, so a new Node needs them again.
    local pkg missing=()
    for pkg in pnpm typescript tsx ts-node; do
        npm ls -g --depth=0 "$pkg" &>/dev/null || missing+=("$pkg")
    done
    if [ "${#missing[@]}" -gt 0 ]; then
        npm install -g "${missing[@]}" || echo "WARN: npm global install failed: ${missing[*]}"
    fi
    echo "Node.js: $(node --version)"
}

install_python() {
    echo "--- Python tooling (pipx, poetry, uv, debugpy) ---"
    local setup='
        python3 -m pipx --version >/dev/null 2>&1 \
            || python3 -m pip install --break-system-packages pipx 2>/dev/null \
            || python3 -m pip install pipx 2>/dev/null || true
        export PATH="$HOME/.local/bin:$PATH"
        for tool in poetry uv debugpy; do
            pipx list --short 2>/dev/null | grep -q "^$tool " || pipx install "$tool" 2>/dev/null || true
        done
    '
    bash -c "$setup"
    as_user "$setup" || true

    cat > /etc/profile.d/python-tools.sh << 'PYEOF'
export PATH="$HOME/.local/bin:$PATH"
PYEOF
    echo "Python: $(python3 --version)"
}

install_php() {
    echo "--- PHP tooling (Composer) ---"
    if ! command -v composer &>/dev/null; then
        curl -sS --retry 3 https://getcomposer.org/installer | php -- --install-dir=/usr/local/bin --filename=composer
    fi
    cat > /etc/profile.d/composer.sh << 'COMPEOF'
export PATH="$HOME/.config/composer/vendor/bin:$HOME/.composer/vendor/bin:$PATH"
COMPEOF
    echo "PHP: $(php -v | head -1)"
    echo "Composer: $(composer --version 2>/dev/null | head -1)"
}

install_go() {
    echo "--- Go ${GO_VERSION} ---"
    local current=""
    [ -x /usr/local/go/bin/go ] && current="$(/usr/local/go/bin/go env GOVERSION 2>/dev/null || true)"
    if [ "$current" != "go${GO_VERSION}" ]; then
        local tmp
        tmp="$(mktemp -d)"
        echo "  Downloading go${GO_VERSION} (${current:-not installed} -> go${GO_VERSION})..."
        # Download fully before touching the existing install.
        fetch "https://go.dev/dl/go${GO_VERSION}.linux-${DEVVM_ARCH}.tar.gz" "$tmp/go.tgz"
        rm -rf /usr/local/go
        tar -C /usr/local -xzf "$tmp/go.tgz"
        rm -rf "$tmp"
    fi

    cat > /etc/profile.d/go.sh << 'GOEOF'
export PATH="/usr/local/go/bin:$HOME/go/bin:$PATH"
export GOPATH="$HOME/go"
GOEOF
    echo "Go: $(/usr/local/go/bin/go version)"
}

install_rust() {
    echo "--- Rust (${RUST_TOOLCHAIN}) ---"
    # shellcheck disable=SC2016
    as_user '
        set -e
        toolchain="'"$RUST_TOOLCHAIN"'"
        explicit="'"${RUST_EXPLICIT:-0}"'"
        [ -f "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"
        if ! command -v rustup >/dev/null 2>&1; then
            echo "  Downloading Rust..."
            curl --proto "=https" --tlsv1.2 -sSf https://sh.rustup.rs \
                | sh -s -- -y --no-modify-path --profile minimal --default-toolchain "$toolchain"
        elif [ "$toolchain" = "stable" ]; then
            # stable moves; only chase it when rust was asked for by name
            [ "$explicit" = "1" ] && rustup update stable
            rustup default stable >/dev/null
        elif ! rustc --version 2>/dev/null | grep -q " $toolchain "; then
            rustup toolchain install "$toolchain" --profile minimal
            rustup default "$toolchain"
        fi
        . "$HOME/.cargo/env"
        echo "Rust: $(rustc --version)"
    ' || echo "WARN: Rust install had issues"

    cat > /etc/profile.d/rust.sh << 'RUSTEOF'
[ -f "$HOME/.cargo/env" ] && source "$HOME/.cargo/env"
RUSTEOF
}

install_java() {
    echo "--- Java ${JAVA_VERSION} (OpenJDK) ---"
    local pkg="openjdk-${JAVA_VERSION}-jdk"
    local home="/usr/lib/jvm/java-${JAVA_VERSION}-openjdk-${DEVVM_ARCH}"
    if ! dpkg -s "$pkg" &>/dev/null; then
        apt_get update -qq
        apt_get install -y -qq "$pkg" >/dev/null
    fi
    if [ -x "$home/bin/java" ]; then
        update-alternatives --set java "$home/bin/java" >/dev/null 2>&1 || true
        update-alternatives --set javac "$home/bin/javac" >/dev/null 2>&1 || true
    else
        home="$(dirname "$(dirname "$(readlink -f "$(command -v java)")")")"
    fi
    cat > /etc/profile.d/java.sh << JAVAEOF
export JAVA_HOME="${home}"
export PATH="\$JAVA_HOME/bin:\$PATH"
JAVAEOF
    echo "Java: $(java --version 2>&1 | head -1)"
}

all=(node python php go rust java)
if [ "$#" -gt 0 ]; then
    targets=("$@")
    RUST_EXPLICIT=1
else
    targets=("${all[@]}")
fi

for t in "${targets[@]}"; do
    case "$t" in
        node|python|php|go|rust|java) "install_$t" ;;
        *) echo "Unknown language: $t (choose from: ${all[*]})" >&2; exit 1 ;;
    esac
done

echo "==> Languages done: ${targets[*]}"
