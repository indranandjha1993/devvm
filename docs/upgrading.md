# Upgrading

How to change the version of anything in the VM without losing data.

## The short version

```bash
devvm versions                 # what is pinned, what is installed
vim provision/versions.env     # change a line, e.g. GO_VERSION=1.23.4
devvm upgrade go               # apply it
```

Two commands do different jobs:

| Command | What it does | Restarts / changes versions? |
|---------|--------------|------------------------------|
| `devvm upgrade` | Syncs the VM with a new devvm release: pushes scripts and configs, runs pending `provision/upgrades/*.sh` | No. Run it after every `brew upgrade devvm`. |
| `devvm upgrade <component>` | Brings one component to the version in `versions.env` | Only that component. |

Neither touches a data directory. `devvm upgrade --check` (with or without a
component) prints the plan and changes nothing.

## Where versions live

Everything devvm pins is in one file: [`provision/versions.env`](../provision/versions.env).

| Component | Key | Apply with |
|-----------|-----|------------|
| Node.js | `NODE_VERSION` — exact (`22.22.2`) or major (`22`) | `devvm upgrade node` |
| Go | `GO_VERSION` | `devvm upgrade go` |
| Java | `JAVA_VERSION` — OpenJDK major | `devvm upgrade java` |
| Rust | `RUST_TOOLCHAIN` — `stable` or exact | `devvm upgrade rust` |
| Prometheus, Grafana, Loki, Promtail, Tempo, cAdvisor | `*_TAG` | `devvm upgrade obs` |
| node / mysqld / postgres / redis exporters | `*_EXPORTER_VERSION` | `devvm upgrade exporters` |
| MinIO, mc | `MINIO_RELEASE`, `MC_RELEASE` | `devvm upgrade minio` |
| Adminer | `ADMINER_VERSION` | `devvm upgrade adminer` |
| dive, ctop | `DIVE_VERSION`, `CTOP_VERSION` | `devvm upgrade tools` |

Notes:

- **Node**: the new version becomes the default and global tools (pnpm,
  TypeScript, tsx) are reinstalled for it. Hosted apps use the default Node, so
  `devvm restart <app>` picks it up. Old versions stay until `fnm uninstall`.
- **Rust** on `stable` is only moved forward when you ask: `devvm upgrade rust`.
- **Observability**: containers are recreated on the new images; the named
  volumes (dashboards, metrics, logs, traces) are kept. Grafana does not
  support downgrades — move tags forward only.
- **MinIO** upstream archived the project and withdrew its downloads, so a
  different `MINIO_RELEASE` is built from source at that tag. The installed
  binary is kept if the build fails, and a copy lives in `/var/backups/devvm/bin`.

### Pins for just this Mac

Editing the installed copy of `versions.env` is lost on `brew upgrade`. For a
personal pin, put the same `KEY=value` lines in `~/.config/devvm/versions.env`:

```bash
mkdir -p ~/.config/devvm
echo 'GO_VERSION=1.23.4' >> ~/.config/devvm/versions.env
devvm upgrade go
```

It is layered over the shipped file on every push. Delete the line (or the
file) and run the component upgrade again to go back.

To change the default for everyone, edit `provision/versions.env` in the repo
and [release](releasing.md).

## MySQL, PostgreSQL, Redis, PHP, Python, Nginx, Docker

These come from Ubuntu's apt and follow the VM's Ubuntu release, so there is no
pin. Each command applies the newest packages for the installed major version:

```bash
devvm upgrade postgres         # backs up, then e.g. 17.10 -> 17.11
devvm upgrade mysql
devvm upgrade redis
devvm upgrade php
```

- `mysql` and `postgres` run `devvm backup` for that database first
  (`--no-backup` skips it).
- apt restarts the service being upgraded — a few seconds of downtime.
- Only packages that are already installed are upgraded, so this can never pull
  in a new major version by accident.

### Moving to a new major version

A new PostgreSQL or MySQL major changes the on-disk format. That is a
migration, and devvm deliberately does not automate it. Take a backup to the
Mac first:

```bash
devvm backup --to ~/Backups/devvm
```

**PostgreSQL** (example 17 → 18), inside `devvm ssh`:

```bash
sudo apt install -y postgresql-common
sudo /usr/share/postgresql-common/pgdg/apt.postgresql.org.sh   # adds the PGDG repo
sudo apt install -y postgresql-18
sudo pg_dropcluster 18 main --stop       # remove the empty cluster apt created
sudo pg_upgradecluster 17 main           # migrates data, moves :5432 to 18
psql -h 127.0.0.1 -U dev devdb -c 'select version()'
sudo pg_dropcluster 17 main              # only after checking your data
sudo apt remove -y postgresql-17
```

Then `devvm upgrade databases` re-applies the listen/auth settings to the new
cluster's config.

**MySQL**: install the new server package over the old one
(`sudo apt install mysql-server-X.Y`); MySQL upgrades the data directory in
place on first start. There is no downgrade — keep the backup.

**Ubuntu release**: rebuilding is cleaner than `do-release-upgrade`. Back up to
the Mac, `devvm reset`, then restore.

## Backups

```bash
devvm backup                          # all databases -> /var/backups/devvm/<timestamp>/ in the VM
devvm backup postgres                 # just one
devvm backup --to ~/Backups/devvm     # onto the Mac; survives `devvm destroy`
```

Each backup has `mysql-all.sql.gz`, `postgres-all.sql.gz`, `redis.rdb` and a
`RESTORE.txt`. Backups inside the VM keep the newest five. MinIO objects are
plain files under `/var/lib/minio/data` and are not dumped; copy that directory
if you need them outside the VM.

Restore, inside `devvm ssh`:

```bash
gunzip -c mysql-all.sql.gz    | sudo mysql -u root
gunzip -c postgres-all.sql.gz | sudo -u postgres psql -f - postgres
```

## Trying a change safely

`DEVVM_VM` points every command at a different VM, so you can rehearse on a
throwaway one while `dev` keeps running:

```bash
DEVVM_VM=scratch ./cli/dev init          # fresh VM from your working tree
DEVVM_VM=scratch ./cli/dev upgrade go
DEVVM_VM=scratch ./cli/dev verify
DEVVM_VM=scratch ./cli/dev destroy
```

## Adding or changing a stack

1. Installer: `provision/install-<name>.sh`. Source `lib.sh`, read versions
   from `versions.env`, and make it idempotent — skip when the pinned version
   is already installed, restart a service only if something changed.
2. Pin: add the key to `provision/versions.env`.
3. CLI (`cli/dev`): add the name to `_component_script` and
   `UPGRADE_COMPONENTS`; call the installer from `_provision`; add it to
   `_resolve_stack` if it is a service.
4. Report and checks: a `row` in `provision/versions.sh`, a check in `verify.sh`.
5. Existing VMs: a `provision/upgrades/X.Y.Z.sh` that runs the installer, named
   for the release that ships it.
6. Docs and completions, then `make lint test`.
