# Solution — Helm Install, Upgrade, and Rollback

## Root cause / approach

Helm installs a chart as a versioned release. Each `install`/`upgrade` creates a revision; `helm rollback` returns the release to a previous revision by reapplying its values.

## Steps

```bash
helm repo add bitnami https://charts.bitnami.com/bitnami
helm repo update

helm install web bitnami/nginx \
  --namespace exercise-13 --create-namespace \
  --set replicaCount=2

kubectl get pods -n exercise-13
kubectl rollout status deployment/web -n exercise-13

helm upgrade web bitnami/nginx \
  --namespace exercise-13 --set replicaCount=3

helm history web -n exercise-13      # 2 revisions

helm rollback web 1 -n exercise-13
kubectl rollout status deployment/web -n exercise-13
```

## Verification

```bash
helm status web -n exercise-13
helm history web -n exercise-13
kubectl get deployment -n exercise-13
bash validate.sh
```

## Notes

- If `bitnami/nginx` is no longer available, use another nginx chart while keeping the `web` release, the `exercise-13` namespace, and `replicaCount`.
- After the rollback, `helm history` shows a third revision; the Deployment must have exactly 2 ready replicas.
- `reset.sh` uninstalls the `web` release and then deletes the `exercise-13` namespace.
