# Exercise 21 — Jobs and CronJobs

**Environment: both · ~12 minutes**

## Tasks

1. In the `default` namespace, create a Job named `cleanup-job` that uses image `busybox:1.37` and runs `echo "Cleanup complete"` with `completions=3` and `parallelism=1`.
2. Verify the Job completes with 3 successful runs and check the Pod logs.
3. In the `default` namespace, create a CronJob named `hourly-backup` that uses image `busybox:1.37`, runs `sh -c 'date; echo Backup complete'`, schedules `0 * * * *`, and keeps `successfulJobsHistoryLimit=3`.
4. Verify the CronJob schedule.
5. Manually trigger the CronJob once, creating a Job named `manual-backup-check`.
6. Verify the manual Job ran and logged its output.

## Cleanup

```bash
bash reset.sh
```
