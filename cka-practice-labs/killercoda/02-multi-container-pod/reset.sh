#!/usr/bin/env bash
set -euo pipefail

kubectl delete namespace exercise-02 --ignore-not-found=true
