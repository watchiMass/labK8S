# Exercise 14 — Kustomize: Base and Overlay

**Environment: both · ~15 minutes**

## Tasks

1. Create this directory structure:
   ```
   kustomize-lab/
     base/
       deployment.yaml
       service.yaml
       kustomization.yaml
     overlays/
       staging/
         kustomization.yaml
   ```
2. In the base:
   - A Deployment named `app` with image `nginx:1.27` and 1 replica.
   - A ClusterIP Service named `app-svc` on port 80.
   - A `kustomization.yaml` listing both resources.
3. In the staging overlay:
   - Set the namespace to `exercise-14`.
   - Patch the replica count to 3.
   - Add the common label `env: staging`.
4. Create the namespace `exercise-14`.
5. Apply the staging overlay with `kubectl apply -k`.
6. Verify that 3 Pods are running in `exercise-14` with the label `env=staging`.

## Cleanup

```bash
bash reset.sh
```
