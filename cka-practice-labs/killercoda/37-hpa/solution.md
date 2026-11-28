# Solution — HorizontalPodAutoscaler apache-server

## Root cause / approach

The HPA must target the `apache-deployment` Deployment, keep between 1 and 4
replicas, and scale on an average CPU utilization of 50%. The scale-down
behavior must wait 30 seconds before reducing the replica count. `setup.sh`
installs `metrics-server` if needed, because the HPA needs `metrics.k8s.io`
metrics.

## Steps

```bash
cat <<'EOF' | kubectl apply -f -
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: apache-server
  namespace: autoscale
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: apache-deployment
  minReplicas: 1
  maxReplicas: 4
  metrics:
  - type: Resource
    resource:
      name: cpu
      target:
        type: Utilization
        averageUtilization: 50
  behavior:
    scaleDown:
      stabilizationWindowSeconds: 30
EOF
```

## Verification

```bash
bash validate.sh
```

## Notes

- The `apache-deployment` Deployment must have `requests.cpu` for the CPU
  utilization rate to be computable; `setup.sh` already sets it.
- Check the state with `kubectl get hpa apache-server -n autoscale`: `TARGETS`
  should show a percentage, not `<unknown>`. If it is `<unknown>`, wait for
  `metrics-server` to collect metrics (`kubectl top pods -n autoscale`).
- `reset.sh` deletes the `autoscale` namespace and removes `metrics-server`
  only if this lab installed it.
