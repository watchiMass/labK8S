#!/usr/bin/env bash
set -euo pipefail

# Delete StatefulSet (pods will also be deleted)
kubectl delete statefulset mysql --ignore-not-found=true

# Delete headless Service
kubectl delete service mysql --ignore-not-found=true

# Delete only claims created by the mysql StatefulSet.
kubectl get pvc -o name 2>/dev/null \
  | { grep -E '^persistentvolumeclaim/data-mysql-[0-9]+$' || true; } \
  | xargs -r kubectl delete
