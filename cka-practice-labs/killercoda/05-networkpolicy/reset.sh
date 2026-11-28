#!/usr/bin/env bash
set -euo pipefail

kubectl delete namespace exercise-05 --ignore-not-found=true
