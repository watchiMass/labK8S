#!/usr/bin/env bash
set -euo pipefail

kubectl delete namespace exercise-06 --ignore-not-found=true
