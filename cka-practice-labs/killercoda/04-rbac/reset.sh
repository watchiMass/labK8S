#!/usr/bin/env bash
set -euo pipefail

kubectl delete namespace exercise-04 --ignore-not-found=true
kubectl delete clusterrole node-viewer --ignore-not-found=true
kubectl delete clusterrolebinding dev-node-access --ignore-not-found=true
