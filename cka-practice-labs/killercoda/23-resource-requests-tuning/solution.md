# Solution — Tune requests so three replicas fit

## Root cause / approach

The scheduler sums Pod `requests` per node and only places a Pod when the total stays below allocatable capacity. Three replicas at `500m` CPU and `512Mi` memory can therefore leave Pods `Pending` when the remaining capacity is insufficient. Lowering requests below those values lets all three replicas fit.

## Steps

```bash
kubectl create namespace exercise-23
kubectl create deployment webapp -n exercise-23 --image=nginx:1.27 --replicas=3

# 1. Initial requests from the task
kubectl set resources deployment/webapp -n exercise-23 \
  --requests=cpu=500m,memory=512Mi

# 2. Observe Pending Pods and the real node capacity
kubectl get pods -n exercise-23 -o wide
kubectl describe node | grep -A8 'Allocated resources'

# 3. Lower below 500m and 512Mi (example that fits on 2 nodes)
kubectl set resources deployment/webapp -n exercise-23 \
  --requests=cpu=100m,memory=128Mi

kubectl rollout status deployment/webapp -n exercise-23 --timeout=180s
kubectl get pods -n exercise-23 -o wide
```

## Verification

```bash
bash validate.sh
```

## Notes

- The validator requires 3 available replicas, 3 `Running` Pods, and requests **strictly lower** than `500m` CPU and `512Mi` memory per container, identical across containers (one container here).
- Adjust the values to `kubectl describe node`: `3 x 100m = 300m` and `3 x 128Mi = 384Mi`. If Pods stay `Pending`, go lower (for example `50m` and `64Mi`), but never above the original values.
- `setup.sh` refuses a cluster with fewer than two nodes.
