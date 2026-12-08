#!/usr/bin/env bash
# Pull the observability images pinned in versions.env and (re)create the
# containers. Named volumes are kept, so dashboards, metrics, logs and traces
# survive an image upgrade.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

echo "=== Observability stack ==="
obs_compose pull --quiet
obs_compose up -d --remove-orphans
obs_compose ps --format 'table {{.Name}}\t{{.Image}}\t{{.Status}}'
