# Exercise 05 — NetworkPolicy

**Environment: both · ~15 minutes**

## Lab Requirements

- A disposable cluster with a CNI that enforces NetworkPolicies (for example, Calico or Cilium).
- Minikube's default CNI does not enforce NetworkPolicies.

Run `bash setup.sh` to create the namespace, the `frontend`, `backend`, and `attacker` Pods, and to confirm that traffic works before a policy exists.

## Tasks

1. Confirm that `frontend` can reach `backend` by Pod IP before a policy exists.
2. Create a NetworkPolicy named `backend-policy` that:
   - Applies to Pods with label `role=backend`.
   - Allows ingress only from Pods with label `role=frontend` on TCP port 80.
   - Allows egress to DNS on UDP and TCP port 53.
3. Verify that `frontend` can still reach `backend` by Pod IP.
4. Verify that `attacker` cannot reach `backend`.

## Verify

```bash
BACKEND_IP=$(k get pod backend -n exercise-05 -o jsonpath='{.status.podIP}')

# Should succeed
k exec frontend -n exercise-05 -- wget -qO- -T 3 "http://$BACKEND_IP"

# Should fail
k exec attacker -n exercise-05 -- wget -qO- -T 3 "http://$BACKEND_IP"
```

## Cleanup

```bash
bash reset.sh
```
