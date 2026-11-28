# Argo CD Helm Template

**Environment: both · ~12 minutes**

> Installs the Argo CD CRDs if they are missing.

Render the Argo CD Helm chart without installing its CRDs; the CRDs are pre-installed.

## Tasks

1. Add the official Argo CD Helm repository with the name `argocd` (`https://argoproj.github.io/argo-helm`).
2. Create a namespace called `argocd`.
3. Generate a Helm template from Argo CD chart version `7.7.3` with release name `argocd`, rendered into the `argocd` namespace (`--namespace argocd`). If that version is unavailable, use the closest available version.
4. Do not render CRDs (`helm template` does not render `crds/` by default; use `--skip-crds` if your command supports it).
5. Save the generated manifest to `~/argo-helm.yaml`.

## Cleanup

```bash
bash reset.sh
```
