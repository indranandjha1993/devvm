#!/usr/bin/env bash
# Cut a devvm release and point the Homebrew tap at it.
#
#   scripts/release.sh 2.4.1            release
#   scripts/release.sh 2.4.1 --dry-run  show what would happen
#
# Expects the tap checked out next to this repo (override with TAP_DIR).
# Walkthrough and the manual equivalent: docs/releasing.md
set -euo pipefail

ver="${1:-}"
dry="${2:-}"
[[ "$ver" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Usage: scripts/release.sh X.Y.Z [--dry-run]" >&2; exit 1; }

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tap="${TAP_DIR:-$root/../homebrew-tap}"
formula="$tap/Formula/devvm.rb"
tarball="https://github.com/indranandjha1993/devvm/archive/refs/tags/v${ver}.tar.gz"
cd "$root"

die() { echo "release: $*" >&2; exit 1; }
run() { if [[ "$dry" == "--dry-run" ]]; then echo "  would run: $*"; else "$@"; fi; }

# ── Preflight ──
[[ "$(git branch --show-current)" == "main" ]] || die "not on main"
[[ -z "$(git status --porcelain)" ]]           || die "working tree is not clean — commit first"
[[ -f "$formula" ]]                            || die "formula not found at $formula (set TAP_DIR)"
[[ -z "$(git -C "$tap" status --porcelain)" ]] || die "tap working tree is not clean"
git rev-parse -q --verify "refs/tags/v$ver" >/dev/null && die "tag v$ver already exists"
git fetch -q origin
[[ -z "$(git log HEAD..origin/main --oneline)" ]] || die "origin/main has commits you don't — pull first"

make -s lint test >/dev/null || die "lint or tests failed — run 'make lint test'"

[[ -f "provision/upgrades/$ver.sh" ]] \
    || echo "note: no provision/upgrades/$ver.sh — fine if existing VMs need no migration step"

# ── Version bump ──
current="$(sed -n 's/^readonly VERSION="\(.*\)"/\1/p' cli/dev)"
if [[ "$current" != "$ver" ]]; then
    echo "==> Bumping $current -> $ver"
    run sed -i '' "s/^readonly VERSION=\".*\"/readonly VERSION=\"$ver\"/" cli/dev
    run git commit -q -am "Bump to v$ver"
fi

# ── Tag and push ──
echo "==> Tagging v$ver"
run git push -q origin main
run git tag "v$ver"
run git push -q origin "v$ver"

# ── Formula ──
echo "==> Updating Homebrew formula"
if [[ "$dry" == "--dry-run" ]]; then
    echo "  would set url to $tarball and sha256 to its checksum in $formula"
    echo "  would commit 'Update devvm to v$ver' in the tap and push"
    exit 0
fi

sha=""
for _ in 1 2 3 4 5; do
    sha="$(curl -fsSL "$tarball" | shasum -a 256 | awk '{ print $1 }')" && [[ ${#sha} -eq 64 ]] && break
    sha=""; sleep 3
done
[[ -n "$sha" ]] || die "could not download $tarball"

git -C "$tap" pull -q --ff-only origin main
sed -i '' -E "s|/tags/v[0-9]+\.[0-9]+\.[0-9]+\.tar\.gz|/tags/v${ver}.tar.gz|; s|sha256 \"[0-9a-f]{64}\"|sha256 \"${sha}\"|" "$formula"
grep -q "v${ver}.tar.gz" "$formula" && grep -q "$sha" "$formula" || die "formula edit did not apply"
git -C "$tap" commit -q -m "Update devvm to v$ver" Formula/devvm.rb
git -C "$tap" push -q origin main

cat <<DONE

Released v$ver
  tag      https://github.com/indranandjha1993/devvm/releases/tag/v$ver
  sha256   $sha

On each Mac:
  brew update && brew upgrade devvm
  devvm upgrade
DONE
