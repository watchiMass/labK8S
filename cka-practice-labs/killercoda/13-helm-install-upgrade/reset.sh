#!/usr/bin/env bash
set -euo pipefail

helm uninstall web -n exercise-13 2>/dev/null || true
kubectl delete namespace exercise-13 --ignore-not-found=true
