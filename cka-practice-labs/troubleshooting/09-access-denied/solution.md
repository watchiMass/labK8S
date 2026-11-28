# Solution — Access denied

> Read this after attempting the exercise.

## Symptom

The logs of the `reporter` Deployment show `forbidden` errors:

```bash
kubectl -n cka-t09 logs deployment/reporter --tail=20
```

```
Error from server (Forbidden): pods is forbidden: User
"system:serviceaccount:cka-t09:report-runner" cannot list resource "pods" ...
REPORT_FORBIDDEN
```

## Diagnosis

### 1. Check the ServiceAccount permissions

```bash
kubectl auth can-i list pods \
  --as=system:serviceaccount:cka-t09:report-runner -n cka-t09
kubectl auth can-i get pods \
  --as=system:serviceaccount:cka-t09:report-runner -n cka-t09
```

Both answers are `no`.

### 2. Inspect the Role and the RoleBinding

```bash
kubectl -n cka-t09 get role pod-reader -o yaml
kubectl -n cka-t09 get rolebinding report-runner-binding -o yaml
kubectl -n cka-t09 get serviceaccounts
```

The `pod-reader` Role is correct (`get`, `list` on `pods`). However, the
RoleBinding's subject does not match any ServiceAccount:

```yaml
subjects:
  - kind: ServiceAccount
    name: report-run
    namespace: cka-t09
```

The actual ServiceAccount is called `report-runner`. The binding therefore applies
to no one, and the API responds `Forbidden`.

## Fix

Correct the subject name (JSON patch or edit):

```bash
kubectl -n cka-t09 patch rolebinding report-runner-binding --type=json -p '
[
  {"op": "replace", "path": "/subjects/0/name", "value": "report-runner"}
]
'
```

Or delete then recreate the binding:

```bash
kubectl -n cka-t09 delete rolebinding report-runner-binding
kubectl -n cka-t09 create rolebinding report-runner-binding \
  --role=pod-reader \
  --serviceaccount=cka-t09:report-runner
```

The existing Role already limits permissions to `get`/`list` on `pods` in the
`cka-t09` namespace: no ClusterRole is needed, and none must be
created (that would grant access in all namespaces).

## Verification

```bash
kubectl auth can-i list pods \
  --as=system:serviceaccount:cka-t09:report-runner -n cka-t09       # yes
kubectl auth can-i get secrets \
  --as=system:serviceaccount:cka-t09:report-runner -n cka-t09       # no
kubectl auth can-i list pods \
  --as=system:serviceaccount:cka-t09:report-runner -n default       # no
kubectl -n cka-t09 logs deployment/reporter --tail=10                # REPORT_OK
```

The reporter eventually logs `REPORT_OK` on the next cycle (5 s).

## Why this is realistic

- A RoleBinding whose subject does not match any ServiceAccount is a
  frequent mistake after a rename or a copy-paste: no error is reported
  at creation time, only requests fail at runtime.
- `kubectl auth can-i --as=...` is the reference RBAC diagnostic tool: it
  evaluates exactly what the API would answer to this ServiceAccount.
- The Role/ClusterRole distinction is essential: a Role and a RoleBinding
  limit rights to a namespace, whereas a ClusterRoleBinding extends them to
  the whole cluster. The task explicitly requires the `cka-t09` scope.
