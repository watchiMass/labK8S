# Solution — Install Argo CD and deploy guestbook

## Root cause / approach

Argo CD is a GitOps controller: an `Application` resource describes the Git repository, revision, path and destination. The controller clones the repository and syncs the manifests. The official installation (CRDs + controllers) requires Internet, both from the workstation and from the cluster Pods. `CreateNamespace=true` creates `argocd-demo`, and `automated` enables continuous synchronization.

## Steps

```bash
kubectl create namespace argocd
kubectl apply -n argocd -f \
  https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
kubectl rollout status deployment/argocd-server -n argocd --timeout=300s

cat > application.yaml <<'EOF'
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: guestbook
  namespace: argocd
spec:
  project: default
  source:
    repoURL: https://github.com/argoproj/argocd-example-apps.git
    targetRevision: HEAD
    path: guestbook
  destination:
    server: https://kubernetes.default.svc
    namespace: argocd-demo
  syncPolicy:
    automated: {prune: true, selfHeal: true}
    syncOptions: [CreateNamespace=true]
EOF

kubectl apply -f application.yaml

# Wait for Synced/Healthy
for _ in $(seq 1 120); do
  s=$(kubectl get application guestbook -n argocd \
    -o jsonpath='{.status.sync.status}/{.status.health.status}')
  [[ "$s" == "Synced/Healthy" ]] && break
  sleep 2
done
kubectl get application guestbook -n argocd

# UI (optional): admin password, then port-forward
kubectl -n argocd get secret argocd-initial-admin-secret \
  -o jsonpath='{.data.password}' | base64 -d; echo
kubectl port-forward svc/argocd-server -n argocd 8080:443
```

## Verification

```bash
bash validate.sh
```

## Notes

- `automated` must contain at least one field (`prune`, `selfHeal`): an empty map would be serialized as `{}` and the validator would treat it as false.
- Internet is required for the Argo CD images and the repository clone.
- The upstream `guestbook` path deploys a Deployment named `guestbook-ui`; the validator waits for `deployment/guestbook-ui` in `argocd-demo`.
- `reset.sh` deletes `application.yaml`, `argocd-demo` and `argocd`; the cluster-scoped CRDs remain.
