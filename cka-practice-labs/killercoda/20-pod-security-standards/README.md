# Exercise 20 — Pod Security Standards

**Environment: both · ~15 minutes**

## Tasks

1. Create a namespace called `exercise-20`.
2. Enforce the `restricted` Pod Security Standard in `exercise-20`.
3. Attempt to run a Pod with a privileged container in `exercise-20`; it should be rejected.
4. Create a namespace called `exercise-20-baseline` that enforces the `baseline` level.
5. Run a Pod named `safe-pod` in `exercise-20-baseline` with `runAsNonRoot: true` and `runAsUser: 1000`; it should succeed.
6. Attempt to run a Pod with `privileged: true` in `exercise-20-baseline`; it should be rejected.
7. Create a namespace called `exercise-20-audit` with `pod-security.kubernetes.io/audit=restricted` and `pod-security.kubernetes.io/warn=restricted`, but no `enforce` label.
8. Run a privileged Pod named `audit-pod` in `exercise-20-audit`; it should be admitted and kubectl should print a warning.
9. Observe the warning. PSS does not store violations in the Pod's annotations; the audit log records them only if API audit logging is enabled.

## Cleanup

```bash
bash reset.sh
```
