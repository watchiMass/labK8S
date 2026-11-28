# Solution — Horizontal Pod Autoscaler

## Root cause / approach

An HPA adjusts a Deployment's replica count based on a metric. With `type: Utilization`, the target is a percentage of the declared CPU requests; the container therefore needs a CPU request, and metrics-server must serve `metrics.k8s.io`.

## Steps

```bash
bash setup.sh   # installs metrics-server if needed
kubectl create namespace exercise-16

cat <<'EOF' | kubectl apply -f -
apiVersion: apps/v1
kind: Deployment
metadata: {name: load-app, namespace: exercise-16}
spec:
  replicas: 1
  selector: {matchLabels: {app: load-app}}
  template:
    metadata: {labels: {app: load-app}}
    spec:
      containers:
      - name: load-app
        image: registry.k8s.io/hpa-example
        ports: [{containerPort: 80}]
        resources:
          requests: {cpu: 50m}
          limits: {cpu: 100m}
EOF
kubectl expose deployment load-app -n exercise-16 --name=load-svc --port=80 --target-port=80
cat <<'EOF' | kubectl apply -f -
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata: {name: load-app-hpa, namespace: exercise-16}
spec:
  scaleTargetRef: {apiVersion: apps/v1, kind: Deployment, name: load-app}
  minReplicas: 1
  maxReplicas: 5
  metrics:
  - type: Resource
    resource:
      name: cpu
      target: {type: Utilization, averageUtilization: 50}
EOF
kubectl get hpa load-app-hpa -n exercise-16
```

Optional load generation (to observe scale-up and then scale-down):
```bash
kubectl run -n exercise-16 load-generator --image=busybox:1.36 --restart=Never -- \
  sh -c 'while true; do wget -q -O- http://load-svc; done'
kubectl get hpa load-app-hpa -n exercise-16 --watch
kubectl delete pod load-generator -n exercise-16
```

## Verification

```bash
kubectl get hpa load-app-hpa -n exercise-16
kubectl get deployment load-app -n exercise-16
bash validate.sh
```

## Notes

- The HPA must be named exactly `load-app-hpa`; `kubectl autoscale` would name the HPA after the target, hence the manifest.
- `setup.sh` checks that metrics-server answers `kubectl top nodes`.
- Scale-up/scale-down is not checked by `validate.sh`; observation is manual and scale-down takes a few minutes.
