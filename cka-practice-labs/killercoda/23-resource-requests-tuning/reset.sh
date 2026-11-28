#!/usr/bin/env bash
set -euo pipefail

kubectl delete namespace exercise-23 --ignore-not-found=true
