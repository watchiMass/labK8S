# PriorityClass

**Environment: both · ~12 minutes**

The `busybox-logger` Deployment runs in the `priority` namespace. The cluster already has at least one user-defined PriorityClass.

## Tasks

1. Create a PriorityClass named `high-priority` for user workloads. Its value must be exactly one less than the highest existing user-defined PriorityClass.
2. Patch the `busybox-logger` Deployment in `priority` to use `high-priority`.

## Cleanup

```bash
bash reset.sh
```
