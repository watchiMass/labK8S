#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"

k() { kubectl "$@"; }

need_kubectl
kubectl get nodes
ensure_local_path
kubectl get storageclass

echo "Storage prerequisites detected. Start the tasks in README.md."
