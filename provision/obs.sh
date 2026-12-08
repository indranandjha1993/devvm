#!/usr/bin/env bash
# Observability compose with image tags from versions.env.
#   obs.sh up -d | stop | restart | ps | logs -f | pull | ...
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

obs_compose "$@"
