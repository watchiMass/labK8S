#!/usr/bin/env bash
set -euo pipefail

kubectl wait --for=condition=complete job/cleanup-job --timeout=180s
kubectl get job cleanup-job -o json | python3 -c '
import json, sys
j = json.load(sys.stdin)
assert j["spec"]["completions"] == 3, j["spec"]["completions"]
assert j.get("status", {}).get("succeeded", 0) == 3, j.get("status", {})
'
kubectl logs job/cleanup-job | grep -Fq 'Cleanup complete'

kubectl get cronjob hourly-backup -o json | python3 -c '
import json, sys
s = json.load(sys.stdin)["spec"]
assert s["schedule"] == "0 * * * *", s["schedule"]
assert s["successfulJobsHistoryLimit"] == 3, s["successfulJobsHistoryLimit"]
container = s["jobTemplate"]["spec"]["template"]["spec"]["containers"][0]
cmd = container.get("command", []) + container.get("args", [])
text = " ".join(cmd)
assert "date" in text and "Backup complete" in text, cmd
'

kubectl wait --for=condition=complete job/manual-backup-check --timeout=120s
kubectl logs job/manual-backup-check | grep -Fq 'Backup complete'
echo "Job and CronJob are compliant, including the manual-backup-check Job."
