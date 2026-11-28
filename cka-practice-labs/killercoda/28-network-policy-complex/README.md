# Exercise 28 — Complex NetworkPolicy

**Environment: both · ~20 minutes**

> Uses the shared namespaces frontend/backend/database; reset deletes them.

## Lab Requirements

- A disposable cluster whose CNI enforces Kubernetes NetworkPolicies (for example, Calico or Cilium).
- Run `bash setup.sh` to create the `frontend`, `backend`, and `database` namespaces and their applications.
- The baseline Pods must be Ready and no NetworkPolicies may exist before you begin.

## Tasks

Create policies that isolate all three application namespaces and meet these requirements:

1. Allow frontend Pods (`tier=frontend`) to reach the backend on TCP port `8080`, and no other application traffic.
2. Allow backend Pods (`tier=backend`) to reach the database on TCP port `6379`, and no other application traffic.
3. Deny backend-to-frontend and frontend-to-database traffic.
4. Allow DNS lookups from Pods in all three namespaces to CoreDNS on UDP and TCP port `53`.
5. Test every allowed and denied flow with `bash validate.sh`.

The test endpoints are `backend-svc.backend.svc.cluster.local:8080`, `frontend-svc.frontend.svc.cluster.local:8080`, and `database-svc.database.svc.cluster.local:6379`.

NetworkPolicy enforcement is CNI-dependent. If a denied connection succeeds, verify the CNI before changing policy rules.

## Cleanup

```bash
bash reset.sh
```
