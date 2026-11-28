#!/usr/bin/env bash
set -euo pipefail

kubectl delete namespace exercise-19 --ignore-not-found=true
