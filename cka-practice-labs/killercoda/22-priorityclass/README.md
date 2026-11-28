# Exercise 22 — PriorityClass

**Environment: both · ~12 minutes**

## Tasks

1. Create a PriorityClass named `cka22-high-priority` with value `1000` and `preemptionPolicy: PreemptLowerPriority`.
2. Create a PriorityClass named `cka22-low-priority` with value `10` and `preemptionPolicy: Never`.
3. In the `default` namespace, create a Pod named `critical-app` using `nginx:1.28` with priority class `cka22-high-priority`.
4. In the `default` namespace, create a Pod named `background-job` using `busybox:1.37`, running `sleep 3600`, with priority class `cka22-low-priority`.
5. Verify both Pods are running and check their `priority` and `priorityClassName` values.
6. If the cluster has spare capacity and you can create resource pressure, observe preemption with a higher-priority Pod. Draining a node uses the eviction API, not preemption.

## Cleanup

```bash
bash reset.sh
```
