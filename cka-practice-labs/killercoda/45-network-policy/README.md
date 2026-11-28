# Network Policy

**Environment: both · ~15 minutes**

> Uses the shared namespaces frontend/backend; reset deletes them.

Two applications are deployed:

- `frontend` in the `frontend` namespace
- `backend` in the `backend` namespace

## Tasks

1. Inspect the NetworkPolicy manifests in `~/network-policies`.
2. Deploy the policy that allows frontend-to-backend traffic in the least permissive way. Deploy only that policy.

## Cleanup

```bash
bash reset.sh
```
