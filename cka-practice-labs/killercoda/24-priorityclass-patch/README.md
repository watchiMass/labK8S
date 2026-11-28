# Exercise 24 — PriorityClass and Patch Operations

**Environment: both · ~12 minutes**

## Tasks

1. Create a namespace called `exercise-24`.
2. Create a PriorityClass named `cka24-high-priority` with value `999999999` and description `Critical workload`.
3. Create a Deployment named `critical-app` in `exercise-24` with:
   - 1 replica
   - Labels `app=critical-app`
   - Image `busybox:1.36`
   - Command `sleep 3600`
   - No `priorityClassName` yet
4. Use `kubectl patch` to add `priorityClassName: cka24-high-priority` to the Deployment.
5. Verify the Pod has the priority class assigned.
6. Create a PriorityClass named `cka24-low-priority` with value `10`, and a Deployment named `background-app` with labels `app=background-app`, image `busybox:1.36`, command `sleep 3600`, and priority class `cka24-low-priority`.
7. Compare the priorities of both Pods. Observing the scheduling order requires resource pressure.

## Cleanup

```bash
bash reset.sh
```
