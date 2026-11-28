# Solution — Distribute resources across 3 replicas

## Root cause / approach

The `wordpress-resources` Deployment has neither `requests` nor `limits`. For
the 3 Pods to fit on the node, each Pod must request a share of the total
available (allocatable / 3), with the same values for the init container and
the main container. This solution uses a conservative `250m` CPU and `256Mi`
memory for both containers.

## Steps

```bash
# 1. Check the node allocatable resources (to adjust if needed)
kubectl get node -o custom-columns=\
NAME:.metadata.name,CPU:.status.allocatable.cpu,MEM:.status.allocatable.memory

# 2. Scale the Deployment down to zero before editing
kubectl scale deployment wordpress-resources --replicas=0

# 3. Add identical requests/limits to the initContainer and the container
kubectl patch deployment wordpress-resources --type=json -p '[
  {"op":"add","path":"/spec/template/spec/initContainers/0/resources",
   "value":{"requests":{"cpu":"250m","memory":"256Mi"},
            "limits":{"cpu":"250m","memory":"256Mi"}}},
  {"op":"add","path":"/spec/template/spec/containers/0/resources",
   "value":{"requests":{"cpu":"250m","memory":"256Mi"},
            "limits":{"cpu":"250m","memory":"256Mi"}}}
]'

# 4. Scale back to 3 replicas
kubectl scale deployment wordpress-resources --replicas=3
kubectl rollout status deployment/wordpress-resources --timeout=180s
```

## Verification

```bash
bash validate.sh
```

## Notes

- The validator requires non-zero `requests` and `limits`, identical between
  the initContainer and the main container, and 3 available replicas.
- Values must stay at or below `allocatable / 3` so all 3 Pods can be
  scheduled; adapt the example to the node size.
- `limits` equal to `requests` gives a `Guaranteed` QoS profile, which keeps
  the Pods stable.
