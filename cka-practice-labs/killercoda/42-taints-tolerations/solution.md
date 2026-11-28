# Solution — Taint node01 and create a tolerating Pod

## Root cause / approach

A `NoSchedule` taint repels Pods that do not tolerate it. To force a specific
Pod onto `node01`, add a toleration matching the taint and set
`nodeName: node01`, which bypasses the scheduler but requires the Pod to
tolerate the taint to be admitted by the kubelet.

## Steps

```bash
# Run on the control-plane node (base)

# 1. Apply the taint on node01
kubectl taint node node01 PERMISSION=granted:NoSchedule

# 2. Create the tolerating Pod, placed directly on node01
cat <<'EOF' | kubectl apply -f -
apiVersion: v1
kind: Pod
metadata:
  name: node01-pod
  labels:
    exercise: cka-prep-42
spec:
  nodeName: node01
  tolerations:
  - key: PERMISSION
    operator: Equal
    value: granted
    effect: NoSchedule
  containers:
  - name: busybox
    image: busybox:1.36
    command: ["sleep", "3600"]
EOF

kubectl wait --for=condition=Ready pod/node01-pod --timeout=120s
```

## Verification

```bash
bash validate.sh
```

## Notes

- The taint has the form `key=value:effect`; the toleration must repeat
  exactly `PERMISSION`, `granted`, and `NoSchedule`.
- `nodeName` bypasses the scheduler: if the taint were not tolerated, the
  kubelet would reject the Pod.
- `reset.sh` removes the taint and deletes `node01-pod`.
