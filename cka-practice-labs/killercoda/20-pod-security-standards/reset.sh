#!/usr/bin/env bash
set -euo pipefail

kubectl delete namespace exercise-20 exercise-20-baseline exercise-20-audit --ignore-not-found=true
