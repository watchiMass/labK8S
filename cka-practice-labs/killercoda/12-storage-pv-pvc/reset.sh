#!/usr/bin/env bash
set -euo pipefail

kubectl delete namespace exercise-12 --ignore-not-found=true
kubectl delete persistentvolume my-pv --ignore-not-found=true
echo "The hostPath /data/exercise-12 is preserved to avoid any data loss."