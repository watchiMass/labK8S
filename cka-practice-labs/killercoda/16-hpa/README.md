# Exercise 16 — Horizontal Pod Autoscaler

**Environment: both · ~15 minutes**

> Installs metrics-server if it is missing.

## Lab Requirements

- metrics-server installed and serving the `metrics.k8s.io` API.

## Tasks

1. Create a namespace called `exercise-16`.
2. Verify that metrics-server is available.
3. Create a Deployment named `load-app` with:
   - Image `registry.k8s.io/hpa-example` (or `nginx:1.27`).
   - 1 replica.
   - CPU request `50m` and CPU limit `100m`.
4. Expose it with a ClusterIP Service named `load-svc` on port 80 that selects the `load-app` Pods.
5. Create an HPA named `load-app-hpa` targeting `load-app` with:
   - Minimum 1 replica and maximum 5 replicas.
   - Target CPU utilization of 50% (`type: Utilization`, `averageUtilization: 50`).
6. Verify the HPA spec uses `Utilization`, not `AverageValue`.
7. Generate load against the Service and observe the HPA scale up.
8. Stop the load and observe the HPA scale back down.

## Verify

```bash
k get hpa load-app-hpa -n exercise-16
k get hpa load-app-hpa -n exercise-16 --watch
k get pods -n exercise-16 --watch
```

Scale-down can take a few minutes after the load stops.

## Cleanup

```bash
bash reset.sh
```
