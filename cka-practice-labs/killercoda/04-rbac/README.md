# Exercise 04 — RBAC

**Environment: both · ~12 minutes**

## Tasks

1. Create a namespace called `exercise-04`.
2. Create a ServiceAccount named `dev-sa` in `exercise-04`.
3. Create a Role named `pod-manager` in `exercise-04` that allows:
   - `get`, `list`, `watch`, `create`, `delete` on `pods`
   - `get`, `list` on `services`
4. Create a RoleBinding named `dev-pod-access` that binds `pod-manager` to `dev-sa`.
5. Create a ClusterRole named `node-viewer` that allows `get`, `list` on `nodes`.
6. Create a ClusterRoleBinding named `dev-node-access` that binds `node-viewer` to `dev-sa`.

## Verify

```bash
# Should return "yes"
k auth can-i list pods -n exercise-04 --as=system:serviceaccount:exercise-04:dev-sa

# Should return "no"
k auth can-i list pods -n default --as=system:serviceaccount:exercise-04:dev-sa

# Should return "yes"
k auth can-i list nodes --as=system:serviceaccount:exercise-04:dev-sa

# Should return "no"
k auth can-i delete services -n exercise-04 --as=system:serviceaccount:exercise-04:dev-sa
k auth can-i delete deployments -n exercise-04 --as=system:serviceaccount:exercise-04:dev-sa

# List all permissions in the namespace
k auth can-i --list --as=system:serviceaccount:exercise-04:dev-sa -n exercise-04
```

## Cleanup

```bash
bash reset.sh
```
