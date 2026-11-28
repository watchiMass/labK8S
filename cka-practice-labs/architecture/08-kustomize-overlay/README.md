# Kustomize production overlay

**Level 2 · 10 minutes · 85 points · Environment: both**

The directory `base/` contains a reusable Kustomize base:

- Deployment `web` (1 replica, image `nginx:1.25-alpine`, container port 80);
- Service `web` (port 80).

The directory `overlays/prod/` contains a `kustomization.yaml` that only
references the base and sets the target namespace. Namespace `cka-a08`
already exists.

## Task

Complete the `prod` overlay and deploy it, without modifying the base, so that
the live resources have the following properties:

1. Deployed with `kubectl apply -k overlays/prod`.
2. The Deployment and the Service are both named `prod-web`.
3. Deployment `prod-web` runs **3 replicas** of `nginx:1.27-alpine` and is
   Ready.
4. The label `tier=frontend` is present on:
   - the Deployment metadata;
   - the Pod template and the running Pods;
   - the Service metadata.
5. All live resources are in namespace `cka-a08`.
6. The files under `base/` remain unchanged: image tag `1.25-alpine` and one
   replica. Do not patch or scale the live resources after applying them.

Only the Kustomize and Kubernetes documentation may be used.

## Prerequisites

- `kubectl` with built-in Kustomize support (`kubectl apply -k`).
- Namespace `cka-a08` (created by `setup.sh`).
- Image `nginx:1.27-alpine` must be pullable.

## Workflow

```bash
bash setup.sh      # prepare the scenario
cat README.md      # solve the task here
bash validate.sh   # run until every check passes
bash reset.sh      # clean up (even if unsolved)
```
