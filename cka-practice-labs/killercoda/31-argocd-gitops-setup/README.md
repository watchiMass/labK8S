# Exercise 31 — Argo CD Setup and GitOps Deployment

**Environment: both · ~25 minutes**

> Installs Argo CD (large images); reset removes its namespaces.

## Lab Requirements

- A disposable cluster with Internet access from cluster Pods.
- Run `bash setup.sh` to verify that Argo CD is not already installed.
- The official install manifest includes the `Application` CRD. Do not remove cluster-scoped Argo CD CRDs during cleanup if another installation may use them.

## Tasks

1. Create the namespace `argocd`.
2. Install Argo CD using `https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml`.
3. Wait until the `argocd-server` Deployment is Ready.
4. Create an `Application` named `guestbook` in `argocd` with:
   - Repository: `https://github.com/argoproj/argocd-example-apps.git`
   - Revision: `HEAD`
   - Path: `guestbook`
   - Destination namespace: `argocd-demo`
   - Automatic namespace creation and synchronization enabled.
5. Save the manifest as `application.yaml` and apply it.
6. Wait for the Application to become `Synced` and `Healthy`, then confirm the `guestbook` Deployment is Ready in `argocd-demo`.

## Cleanup

```bash
bash reset.sh
```
