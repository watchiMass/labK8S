#!/usr/bin/env bash
set -euo pipefail

k() { kubectl "$@"; }

echo "The upgrade is irreversible. Delete only the disposable cluster with the tool that created it."
