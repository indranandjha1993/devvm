# CLI Reference

## Lifecycle

| Command | Description |
|---------|-------------|
| `devvm init` | Create VM and install everything |
| `devvm start` | Start the VM |
| `devvm stop` | Stop the VM |
| `devvm restart` | Restart the VM |
| `devvm reset` | Destroy and rebuild from scratch |
| `devvm destroy` | Delete VM permanently |

## Versions, Upgrades, Backups

| Command | Description |
|---------|-------------|
| `devvm versions` | Pinned (`provision/versions.env`) vs installed |
| `devvm upgrade` | Sync the VM with this devvm version — run after `brew upgrade devvm` |
| `devvm upgrade <component>` | Bring one component to its pinned version |
| `devvm upgrade --check [component]` | Show the plan, change nothing |
| `devvm backup [all\|mysql\|postgres\|redis]` | Dump databases to `/var/backups/devvm` in the VM |
| `devvm backup --to <dir>` | Dump to a directory on the Mac |

**Components pinned in `versions.env`**: `node`, `go`, `rust`, `java`, `languages`, `minio`, `adminer`, `obs`, `exporters`, `tools`, `renderer`.
**Components from apt** (newest packages; databases are backed up first): `mysql`, `postgres`, `redis`, `php`, `python`, `nginx`, `docker`.

See [Upgrading](upgrading.md).

## Stack Control

All lifecycle commands accept a target to operate on a single stack:

```bash
devvm start mysql
devvm stop redis
devvm restart grafana
devvm logs prometheus
devvm reset postgres           # resets credentials to defaults
```

**Available targets**: `mysql`, `postgres`, `redis`, `minio`, `nginx`, `adminer`, `renderer`, `grafana`, `prometheus`, `loki`, `tempo`, `promtail`, `cadvisor`, `obs` (all observability), or any registered app name.

## Applications

| Command | Description |
|---------|-------------|
| `devvm app add <name> --path <dir> --type <type>` | Register an app |
| `devvm app create <name> --template <type>` | Scaffold and register |
| `devvm app list` | List all apps |
| `devvm app remove <name>` | Unregister an app |

## Databases

| Command | Description |
|---------|-------------|
| `devvm db mysql` | MySQL shell |
| `devvm db psql` | PostgreSQL shell |
| `devvm db redis` | Redis CLI |
| `devvm db minio <args>` | MinIO client (`mc`) with alias `local` |

## Credentials

| Command | Description |
|---------|-------------|
| `devvm creds` | List all (passwords masked) |
| `devvm creds show <service>` | Show full credentials |
| `devvm creds set <service> --pass X` | Update credentials |
| `devvm creds reset <service>` | Reset to defaults |

## Debugging

| Command | Description |
|---------|-------------|
| `devvm debug python <file>` | debugpy on :5678 |
| `devvm debug node <file>` | Inspector on :9229 |
| `devvm debug php` | Xdebug instructions |
| `devvm debug go [pkg]` | Delve on :2345 |
| `devvm debug java <class>` | JDWP on :5005 |

## Access

| Command | Description |
|---------|-------------|
| `devvm ssh` | Shell into VM |
| `devvm ssh <command>` | Run a single command |
| `devvm run <cmd>` | Run as user |
| `devvm exec <cmd>` | Run as root |
| `devvm open grafana` | Open web UI in browser |

## Info

| Command | Description |
|---------|-------------|
| `devvm status` | Show everything |
| `devvm ports` | Port map |
| `devvm verify` | Health check |
| `devvm version` | Version |
| `devvm help` | Help |

## Shell Completions

Homebrew installs both automatically. With `make install`:

**Bash** — add to `~/.bashrc`:
```bash
source /usr/local/etc/bash_completion.d/devvm
```

**Zsh** — installed to `/usr/local/share/zsh/site-functions/_devvm`.

## Environment

| Variable | Purpose |
|----------|---------|
| `DEVVM_VM` | VM to operate on (default `dev`). `DEVVM_VM=scratch devvm init` makes a throwaway VM. |
| `DEVVM_HOME` | Directory holding `provision/`, `cloud-init/`, … if not installed in the usual place |
| `DEVVM_VERSIONS` | Per-machine version pins (default `~/.config/devvm/versions.env`) |
