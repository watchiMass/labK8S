#!/usr/bin/env bash
set -euo pipefail

kubectl delete namespace exercise-17 --ignore-not-found=true
kubectl get pods -A --no-headers -o custom-columns=NS:.metadata.namespace,NAME:.metadata.name 2>/dev/null \
  | awk '$2 ~ /^node-debugger-/ {print $1, $2}' \
  | while read -r ns pod; do
      kubectl delete pod "$pod" -n "$ns" --ignore-not-found=true
    done
echo "Namespace exercise-17 and node-debugger-* pods deleted if present."
