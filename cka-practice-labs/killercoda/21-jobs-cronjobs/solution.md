# Solution — Jobs and CronJobs

## Root cause / approach

A `Job` guarantees a number of successful completions (`completions`) with limited concurrency (`parallelism`). A `CronJob` creates Jobs on a cron schedule; `successfulJobsHistoryLimit` keeps the history. `kubectl create job --from=cronjob/...` manually triggers a Job from the CronJob template.

## Steps

```bash
kubectl apply -f - <<'EOF'
apiVersion: batch/v1
kind: Job
metadata:
  name: cleanup-job
spec:
  completions: 3
  parallelism: 1
  template:
    spec:
      restartPolicy: Never
      containers:
      - name: cleanup
        image: busybox:1.37
        command: ["sh", "-c", "echo Cleanup complete"]
---
apiVersion: batch/v1
kind: CronJob
metadata:
  name: hourly-backup
spec:
  schedule: "0 * * * *"
  successfulJobsHistoryLimit: 3
  jobTemplate:
    spec:
      template:
        spec:
          restartPolicy: Never
          containers:
          - name: backup
            image: busybox:1.37
            command: ["sh", "-c", "date; echo Backup complete"]
EOF

kubectl wait --for=condition=complete job/cleanup-job --timeout=180s
kubectl logs job/cleanup-job

# Manual CronJob trigger
kubectl create job manual-backup-check --from=cronjob/hourly-backup
kubectl wait --for=condition=complete job/manual-backup-check --timeout=120s
kubectl logs job/manual-backup-check
```

## Verification

```bash
bash validate.sh
```

## Notes

- Everything happens in the `default` namespace.
- `cleanup-job` must print `Cleanup complete` three times (one per successful run).
- `reset.sh` deletes `cleanup-job`, `manual-backup-check` and `hourly-backup`.
