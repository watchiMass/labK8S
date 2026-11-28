# Solution — Render the Argo CD Helm chart without CRDs

## Root cause / approach

The task is to produce a local rendering of the `argo-cd` chart with
`helm template`, without installing it and without CRDs. Argo CD CRDs are
assumed to be already present (`setup.sh` installs them if needed). The
`argocd` namespace must exist and be passed via `--namespace`.

## Steps

```bash
# 1. Add the official Helm repository as argocd and refresh it
helm repo add argocd https://argoproj.github.io/argo-helm
helm repo update

# 2. Create the target namespace
kubectl create namespace argocd

# 3. Render the chart into the argocd namespace, without CRDs
helm template argocd argocd/argo-cd \
  --version 7.7.3 \
  --namespace argocd \
  --skip-crds > ~/argo-helm.yaml
```

## Verification

```bash
bash validate.sh
```

## Notes

- The validator only checks the `~/argo-helm.yaml` file: no
  `kind: CustomResourceDefinition`, and the presence of `name: argocd-server`
  and `namespace: argocd`. No real installation is expected.
- If version `7.7.3` is no longer available in the repository, use the closest
  available version (`helm search repo argocd/argo-cd --versions`).
- `setup.sh` refuses to start if the `argocd` namespace or the output file
  already exists; run `reset.sh` in that case.
