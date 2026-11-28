#!/usr/bin/env bash
set -euo pipefail

kubectl delete namespace exercise-32 --ignore-not-found=true
