#!/usr/bin/env bash
set -euo pipefail

kubectl delete namespace exercise-01 --ignore-not-found=true
