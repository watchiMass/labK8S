#!/usr/bin/env bash
set -euo pipefail

kubectl delete pod critical-app --ignore-not-found=true
kubectl delete pod background-job --ignore-not-found=true
kubectl delete priorityclass cka22-high-priority --ignore-not-found=true
kubectl delete priorityclass cka22-low-priority --ignore-not-found=true
