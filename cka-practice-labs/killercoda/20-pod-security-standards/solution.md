# Solution — Pod Security Standards: enforce, baseline and audit

## Root cause / approach

Pod Security Admission (PSS) applies per namespace through the `pod-security.kubernetes.io/<mode>` labels, where `<mode>` is `enforce`, `warn` or `audit`. `enforce` rejects non-compliant Pods, `warn` prints a warning, and `audit` feeds the API audit log. The `restricted` level is stricter than `baseline`. Without an `enforce` label, Pods are admitted.

## Steps

```bash
kubectl create namespace exercise-20
kubectl label namespace exercise-20 pod-security.kubernetes.io/enforce=restricted

kubectl create namespace exercise-20-baseline
kubectl label namespace exercise-20-baseline pod-security.kubernetes.io/enforce=baseline

kubectl create namespace exercise-20-audit
kubectl label namespace exercise-20-audit \
  pod-security.kubernetes.io/audit=restricted \
  pod-security.kubernetes.io/warn=restricted

# Expected rejection under restricted (server-side dry run)
kubectl run rogue-check --image=nginx:1.28 --privileged -n exercise-20 --dry-run=server

# Compliant Pod under baseline
kubectl apply -f - <<'EOF'
apiVersion: v1
kind: Pod
metadata:
  name: safe-pod
  namespace: exercise-20-baseline
spec:
  securityContext:
    runAsNonRoot: true
    runAsUser: 1000
  containers:
  - name: app
    image: busybox:1.36
    command: ["sh", "-c", "sleep 3600"]
EOF

# Expected rejection under baseline
kubectl run priv-check --image=nginx:1.28 --privileged -n exercise-20-baseline --dry-run=server

# Admitted with a warning: there is no enforce label in this namespace
kubectl run audit-pod --image=nginx:1.28 --privileged -n exercise-20-audit
```

## Verification

```bash
bash validate.sh
```

## Notes

- PSS warnings are emitted by the API server and displayed by `kubectl`; they are not stored in the Pod annotations. The audit log records them only when audit logging is enabled.
- Both privileged attempts must fail; if they succeed, PSS is not enabled on the cluster.
- `reset.sh` deletes the three namespaces.
