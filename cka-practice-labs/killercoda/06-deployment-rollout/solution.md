# Solution — Deployment Rolling Update and Rollback

## Root cause / approach

A Deployment manages one ReplicaSet per revision. `RollingUpdate` with `maxUnavailable=0` guarantees that no Pod is unavailable during the update. The `kubernetes.io/change-cause` annotation documents each revision.

## Steps

```bash
kubectl create namespace exercise-06

cat <<'EOF' | kubectl apply -f -
apiVersion: apps/v1
kind: Deployment
metadata:
  name: webapp
  namespace: exercise-06
  annotations:
    kubernetes.io/change-cause: "initial rollout with nginx:1.28"
spec:
  replicas: 3
  strategy:
    type: RollingUpdate
    rollingUpdate:
      maxSurge: 1
      maxUnavailable: 0
  selector:
    matchLabels:
      app: webapp
  template:
    metadata:
      labels:
        app: webapp
    spec:
      containers:
      - name: webapp
        image: nginx:1.28
EOF

kubectl rollout status deployment/webapp -n exercise-06

kubectl set image deployment/webapp webapp=nginx:1.29 -n exercise-06
kubectl annotate deployment/webapp -n exercise-06 \
  kubernetes.io/change-cause="upgrade to nginx:1.29" --overwrite
kubectl rollout status deployment/webapp -n exercise-06
kubectl rollout history deployment/webapp -n exercise-06   # 2 revisions

kubectl rollout undo deployment/webapp -n exercise-06
kubectl annotate deployment/webapp -n exercise-06 \
  kubernetes.io/change-cause="rollback to nginx:1.28" --overwrite
```

## Verification

```bash
kubectl rollout status deployment/webapp -n exercise-06
kubectl get deployment webapp -n exercise-06 \
  -o jsonpath='{.spec.template.spec.containers[0].image}{"\n"}'
bash validate.sh
```

## Notes

`rollout history` shows 2 revisions before the rollback; the rollback creates a third one. After the rollback, the image is back to `nginx:1.28` and all 3 replicas are ready.
