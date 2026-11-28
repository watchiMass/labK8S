# Solution — Pod Basics

## Root cause / approach

A Pod is the smallest deployable unit: a manifest describes its containers, resources, and labels. Labels can be changed on a running Pod without recreating it.

## Steps

```bash
kubectl create namespace exercise-01

cat <<'EOF' | kubectl apply -f -
apiVersion: v1
kind: Pod
metadata:
  name: web
  namespace: exercise-01
  labels:
    app: web
    tier: frontend
spec:
  containers:
  - name: web
    image: nginx:1.27
    resources:
      requests:
        memory: 64Mi
        cpu: 100m
      limits:
        memory: 128Mi
        cpu: 250m
EOF

kubectl label pod web -n exercise-01 version=v1
kubectl label pod web -n exercise-01 tier-
```

## Verification

```bash
kubectl wait --for=condition=Ready pod/web -n exercise-01 --timeout=90s
kubectl get pod web -n exercise-01 -o wide
bash validate.sh
```

## Notes

Remove a label with a trailing `-` (`tier-`). The validator requires the final state: `app=web`, `version=v1`, no `tier`, and a Pod IP.
