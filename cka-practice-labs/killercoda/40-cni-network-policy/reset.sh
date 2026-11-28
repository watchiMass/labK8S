#!/usr/bin/env bash
set -euo pipefail

k() { kubectl "$@"; }

printf '%s\n' "No initial resource was created by setup.sh."
