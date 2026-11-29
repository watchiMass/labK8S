#!/usr/bin/env bash
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

kubectl wait --for=condition=complete job/cleanup-job --timeout=180s >/dev/null 2>&1 || true

value=$(kubectl get job cleanup-job \
  -o jsonpath='{.status.conditions[?(@.type=="Complete")].status}' 2>/dev/null || true)
check_eq "Job cleanup-job completed" "$value" "True"

value=$(kubectl get job cleanup-job -o jsonpath='{.spec.completions}' 2>/dev/null || true)
check_eq "Job cleanup-job requires 3 completions" "$value" "3"

value=$(kubectl get job cleanup-job -o jsonpath='{.status.succeeded}' 2>/dev/null || true)
check_eq "Job cleanup-job has 3 successful runs" "$value" "3"

value=$(kubectl logs job/cleanup-job 2>/dev/null || true)
check_contains "Job cleanup-job logs 'Cleanup complete'" "$value" "Cleanup complete"

value=$(kubectl get cronjob hourly-backup -o jsonpath='{.spec.schedule}' 2>/dev/null || true)
check_eq "CronJob hourly-backup uses schedule 0 * * * *" "$value" "0 * * * *"

value=$(kubectl get cronjob hourly-backup -o jsonpath='{.spec.successfulJobsHistoryLimit}' 2>/dev/null || true)
check_eq "CronJob hourly-backup keeps 3 successful Jobs" "$value" "3"

value=$(kubectl get cronjob hourly-backup \
  -o jsonpath='{.spec.jobTemplate.spec.template.spec.containers[0].command[*]} {.spec.jobTemplate.spec.template.spec.containers[0].args[*]}' \
  2>/dev/null || true)
check_contains "CronJob hourly-backup runs date" "$value" "date"
check_contains "CronJob hourly-backup logs 'Backup complete'" "$value" "Backup complete"

kubectl wait --for=condition=complete job/manual-backup-check --timeout=120s >/dev/null 2>&1 || true

value=$(kubectl get job manual-backup-check \
  -o jsonpath='{.status.conditions[?(@.type=="Complete")].status}' 2>/dev/null || true)
check_eq "Job manual-backup-check completed" "$value" "True"

value=$(kubectl logs job/manual-backup-check 2>/dev/null || true)
check_contains "Job manual-backup-check logs 'Backup complete'" "$value" "Backup complete"

summary
