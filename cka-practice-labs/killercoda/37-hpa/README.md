# HPA

**Environment: both · ~15 minutes**

> Installs metrics-server if needed; reset removes it only if this lab installed it.

## Tasks

Create a HorizontalPodAutoscaler named `apache-server` in the `autoscale` namespace with:

1. Target deployment: `apache-deployment`.
2. Target CPU utilization: 50% per Pod.
3. Minimum replicas: 1; maximum replicas: 4.
4. Downscale stabilization window: 30 seconds.

## Cleanup

```bash
bash reset.sh
```
