# Solution — PriorityClass just below user-critical

## Root cause / approach

A `PriorityClass` carries an integer value: the higher it is, the higher the
Pod priority. The highest existing user-defined class is `user-critical`
(`1000000000`). The new `high-priority` class must be exactly one less, i.e.
`999999999`, and then be referenced by the `busybox-logger` Deployment.

## Steps

```bash
# 1. Check the value of the existing class
kubectl get priorityclass user-critical -o jsonpath='{.value}'; echo

# 2. Create high-priority with max - 1
cat <<'EOF' | kubectl apply -f -
apiVersion: scheduling.k8s.io/v1
kind: PriorityClass
metadata:
  name: high-priority
value: 999999999
globalDefault: false
description: "Priority just below user-critical"
EOF

# 3. Make the Deployment use the class
kubectl -n priority patch deployment busybox-logger --type=merge \
  -p '{"spec":{"template":{"spec":{"priorityClassName":"high-priority"}}}}'

kubectl rollout status deployment/busybox-logger -n priority --timeout=120s
```

## Verification

```bash
bash validate.sh
```

## Notes

- The validator ignores system classes (`system-node-critical`,
  `system-cluster-critical`) and `high-priority`, then checks that
  `high-priority` equals `max(other classes) - 1`.
- Changing `priorityClassName` in the template triggers a new ReplicaSet: the
  rollout recreates the Pod.
- `value` must stay below `1000000001`; above that, it would conflict with the
  classes reserved for the system.
