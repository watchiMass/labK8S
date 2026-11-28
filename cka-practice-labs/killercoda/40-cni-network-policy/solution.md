# Solution — Verify that the CNI enforces NetworkPolicy

## Root cause / approach

A NetworkPolicy only takes effect if the CNI implements it. This lab requires
no resource to be created: `setup.sh` only checks the cluster, and
`validate.sh` builds an isolated smoke test itself (temporary namespace,
`backend`, `frontend`, and `attacker` Pods, then a NetworkPolicy). It checks
that `frontend` reaches `backend` on port 80 while `attacker` is blocked. On
this lab, Cilium already enforces NetworkPolicy, so there is nothing to
install.

## Steps

```bash
# 1. Identify the active CNI
kubectl get pods -A -o wide | grep -Ei 'cilium|calico|flannel'

# 2. Check that NetworkPolicy is an available API
kubectl api-resources | grep networkpolicies

# 3. The smoke test is run by the verification step below
```

## Verification

```bash
bash validate.sh
```

## Notes

- The script creates a `cka-cni-smoke-<pid>` namespace, deploys its Pods and
  policy there, then deletes it with a `trap` on exit: nothing is left behind.
- On failure, the validator reports that the attacker reached the backend,
  which means the CNI does not enforce policies.
- `README.md` describes installing Calico v3.28.2 for a cluster without a CNI.
  Never stack Calico on an active CNI (Cilium here): on this lab, the only
  useful step is the verification.
