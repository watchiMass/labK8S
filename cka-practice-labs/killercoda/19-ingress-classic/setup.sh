#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"

k() { kubectl "$@"; }

need_kubectl
ensure_ingress_nginx
echo "No initial objects to create: start the tasks in README.md."
