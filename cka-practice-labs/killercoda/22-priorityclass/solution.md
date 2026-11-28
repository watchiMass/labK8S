# Solution — PriorityClass and Pod priority

## Root cause / approach

A `PriorityClass` assigns an integer value to Pods that reference it through `priorityClassName`. Admission copies that value into `spec.priority`. The scheduler orders Pods by priority and, depending on `preemptionPolicy`, may evict lower-priority Pods (`PreemptLowerPriority`) or never do so (`Never`).

## Steps

```bash
kubectl apply -f - <<'EOF'
apiVersion: scheduling.k8s.io/v1
kind: PriorityClass
metadata:
  name: cka22-high-priority
value: 1000
preemptionPolicy: PreemptLowerPriority
description: "High priority workload"
---
apiVersion: scheduling.k8s.io/v1
kind: PriorityClass
metadata:
  name: cka22-low-priority
value: 10
preemptionPolicy: Never
description: "Low priority workload"
---
apiVersion: v1
kind: Pod
metadata:
  name: critical-app
spec:
  priorityClassName: cka22-high-priority
  containers:
  - name: nginx
    image: nginx:1.28
---
apiVersion: v1
kind: Pod
metadata:
  name: background-job
spec:
  priorityClassName: cka22-low-priority
  containers:
  - name: busybox
    image: busybox:1.37
    command: ["sh", "-c", "sleep 3600"]
EOF

kubectl wait --for=condition=Ready pod/critical-app --timeout=120s
kubectl wait --for=condition=Ready pod/background-job --timeout=120s
kubectl get pods -o custom-columns=NAME:.metadata.name,PRIORITY:.spec.priority,PRIORITYCLASS:.spec.priorityClassName
```

## Verification

```bash
bash validate.sh
```

## Notes

- The exact values are `1000` (high) and `10` (low). `spec.priority` is computed by admission; it is not written in the manifest.
- Preemption is only observable under resource pressure; draining a node uses the eviction API, not preemption.
- Pod priority is immutable: to change it, the Pod must be recreated.
