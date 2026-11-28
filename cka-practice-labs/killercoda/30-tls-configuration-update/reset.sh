#!/usr/bin/env bash
set -euo pipefail

kubectl delete namespace exercise-30 --ignore-not-found=true
