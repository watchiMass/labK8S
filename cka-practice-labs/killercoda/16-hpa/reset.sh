#!/usr/bin/env bash
set -euo pipefail

kubectl delete namespace exercise-16 --ignore-not-found=true
