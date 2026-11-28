#!/usr/bin/env bash
set -euo pipefail

kubectl delete namespace exercise-14 --ignore-not-found=true
rm -rf kustomize-lab/
