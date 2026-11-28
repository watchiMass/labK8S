#!/usr/bin/env bash
set -euo pipefail

kubectl delete namespace exercise-24 --ignore-not-found=true
kubectl delete priorityclass cka24-high-priority cka24-low-priority --ignore-not-found=true
