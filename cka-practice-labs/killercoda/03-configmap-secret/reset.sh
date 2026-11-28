#!/usr/bin/env bash
set -euo pipefail

kubectl delete namespace exercise-03 --ignore-not-found=true
