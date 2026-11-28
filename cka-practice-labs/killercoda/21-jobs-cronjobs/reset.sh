#!/usr/bin/env bash
set -euo pipefail

k() { kubectl "$@"; }

k delete job cleanup-job manual-backup-check --ignore-not-found=true
k delete cronjob hourly-backup --ignore-not-found=true
k delete job --selector cronjob-name=hourly-backup --ignore-not-found=true
