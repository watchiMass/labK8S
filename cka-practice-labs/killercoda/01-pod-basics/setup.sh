#!/usr/bin/env bash
set -euo pipefail

k() { kubectl "$@"; }

kubectl cluster-info >/dev/null
echo "No initial objects to create: start the tasks in README.md."
