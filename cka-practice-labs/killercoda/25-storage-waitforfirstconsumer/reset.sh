#!/usr/bin/env bash
set -euo pipefail

kubectl delete namespace exercise-25 --ignore-not-found=true
kubectl delete persistentvolume cka25-local-pv-1 --ignore-not-found=true
kubectl delete storageclass cka25-local-storage --ignore-not-found=true
echo "The local path /tmp/cka25-pv is not deleted automatically."
