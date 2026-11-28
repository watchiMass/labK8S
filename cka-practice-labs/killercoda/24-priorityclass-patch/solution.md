# Solution — PriorityClass and Deployment patch

## Root cause / approach

Priority is declared on the Deployment **template** (`spec.template.spec.priorityClassName`), not on its metadata. A merge `kubectl patch` adds that field and triggers a new ReplicaSet; the recreated Pods receive the `spec.priority` matching the PriorityClass.

## Steps

```bash
kubectl create namespace exercise-24

kubectl apply -f - <<'EOF'
apiVersion: scheduling.k8s.io/v1
kind: PriorityClass
metadata:
  name: cka24-high-priority
value: 999999999
description: Critical workload
---
apiVersion: scheduling.k8s.io/v1
kind: PriorityClass
metadata:
  name: cka24-low-priority
value: 10
description: Background workload
EOF

kubectl create deployment critical-app -n exercise-24 \
  --image=busybox:1.36 --replicas=1 -- sleep 3600

# Add priority through a patch on the template
kubectl patch deployment critical-app -n exercise-24 --type=merge \
  -p '{"spec":{"template":{"spec":{"priorityClassName":"cka24-high-priority"}}}}'

kubectl create deployment background-app -n exercise-24 \
  --image=busybox:1.36 --replicas=1 -- sleep 3600
kubectl patch deployment background-app -n exercise-24 --type=merge \
  -p '{"spec":{"template":{"spec":{"priorityClassName":"cka24-low-priority"}}}}'

kubectl rollout status deployment/critical-app -n exercise-24 --timeout=120s
kubectl rollout status deployment/background-app -n exercise-24 --timeout=120s
kubectl get pods -n exercise-24 \
  -o custom-columns=NAME:.metadata.name,PRIORITY:.spec.priority,PRIORITYCLASS:.spec.priorityClassName
```

## Verification

```bash
bash validate.sh
```

## Notes

- `999999999` is the maximum value allowed for a user (above one billion, the range is reserved for the system).
- The validator also checks the `Critical workload` description on the high-priority PriorityClass.
- `kubectl patch` changes the template: a new Pod is created and the old one is deleted by the Deployment.
