# Solution — Kustomize: Base and Overlay

## Root cause / approach

Kustomize assembles manifests without templates: a reusable base plus overlays that inject namespace, labels, and overrides. `kubectl apply -k` applies the result.

## Steps

```bash
mkdir -p kustomize-lab/base kustomize-lab/overlays/staging
cat > kustomize-lab/base/deployment.yaml <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata: {name: app, labels: {app: app}}
spec:
  replicas: 1
  selector: {matchLabels: {app: app}}
  template:
    metadata: {labels: {app: app}}
    spec:
      containers:
      - name: app
        image: nginx:1.27
        ports: [{containerPort: 80}]
EOF
cat > kustomize-lab/base/service.yaml <<'EOF'
apiVersion: v1
kind: Service
metadata: {name: app-svc}
spec:
  type: ClusterIP
  selector: {app: app}
  ports: [{port: 80, targetPort: 80}]
EOF
cat > kustomize-lab/base/kustomization.yaml <<'EOF'
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
resources:
- deployment.yaml
- service.yaml
EOF
cat > kustomize-lab/overlays/staging/kustomization.yaml <<'EOF'
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
namespace: exercise-14
resources:
- ../../base
commonLabels:
  env: staging
replicas:
- name: app
  count: 3
EOF

kubectl create namespace exercise-14
kubectl apply -k kustomize-lab/overlays/staging
kubectl rollout status deployment/app -n exercise-14
```

## Verification

```bash
kubectl get pods -n exercise-14 -l env=staging
kubectl get deployment,service -n exercise-14
bash validate.sh
```

## Notes

`commonLabels` adds `env: staging` to metadata and templates, so Pods also carry the label. Run the commands from the exercise directory (the relative path `kustomize-lab/`). `reset.sh` deletes the namespace and the `kustomize-lab/` directory.
