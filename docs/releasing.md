# Releasing

devvm ships through a Homebrew tap. A release is: a version bump and tag in
this repo, then a new `url` + `sha256` in the tap's formula.

| What | Where |
|------|-------|
| Source | `~/Developer/personal/dev-vm` → [indranandjha1993/devvm](https://github.com/indranandjha1993/devvm) |
| Tap | `~/Developer/personal/homebrew-tap` → [indranandjha1993/homebrew-tap](https://github.com/indranandjha1993/homebrew-tap) |
| Formula | `Formula/devvm.rb` in the tap (the only copy) |
| Version | `readonly VERSION="X.Y.Z"` near the top of `cli/dev` |
| Brew's clone of the tap | `$(brew --repository)/Library/Taps/indranandjha1993/homebrew-tap` |
| Installed files | `$(brew --prefix)/bin/devvm`, `$(brew --prefix)/share/devvm/` |

## 1. Make and test the change

```bash
make lint test                           # shellcheck + offline tests
./cli/dev help                           # run the checkout directly
DEVVM_VM=scratch ./cli/dev init          # optional: fresh throwaway VM
```

If VMs that are already provisioned need a step to catch up (install something
new, migrate a config), add `provision/upgrades/X.Y.Z.sh`. `devvm upgrade` runs
every delta newer than the VM's recorded version, in order. Deltas must be
idempotent and must not restart databases.

Commit as usual and push.

## 2. Release

```bash
make release VERSION=X.Y.Z               # or: scripts/release.sh X.Y.Z --dry-run
```

The script checks that both repos are clean and tests pass, bumps `VERSION` if
needed, tags and pushes, downloads the tag tarball for its checksum, then
updates, commits and pushes the formula.

## 3. Upgrade

```bash
brew update && brew upgrade devvm
devvm upgrade                            # sync the VM (non-destructive)
```

If brew does not see the new version, its clone of the tap is stale:

```bash
git -C "$(brew --repository)/Library/Taps/indranandjha1993/homebrew-tap" pull
```

## Doing it by hand

What the script does, for when it cannot run:

```bash
# in dev-vm
sed -i '' 's/^readonly VERSION=".*"/readonly VERSION="X.Y.Z"/' cli/dev
git commit -am "Bump to vX.Y.Z" && git push origin main
git tag vX.Y.Z && git push origin vX.Y.Z

SHA=$(curl -sL https://github.com/indranandjha1993/devvm/archive/refs/tags/vX.Y.Z.tar.gz | shasum -a 256 | awk '{print $1}')

# in homebrew-tap
git pull
sed -i '' -E "s|/tags/v[0-9.]+\.tar\.gz|/tags/vX.Y.Z.tar.gz|; s|sha256 \".*\"|sha256 \"$SHA\"|" Formula/devvm.rb
git commit -am "Update devvm to vX.Y.Z" && git push origin main
```

## When the formula itself must change

The formula installs `cli/dev` as `devvm`, and `cloud-init/`, `provision/`,
`observability/`, `systemd/`, `vscode/`, `docs/` and `verify.sh` into
`share/devvm`. Adding a new top-level directory that the CLI needs at runtime
means adding a line to `def install` in the formula (and to `install` in the
`Makefile`) in the same release. Files inside the existing directories need
nothing.
