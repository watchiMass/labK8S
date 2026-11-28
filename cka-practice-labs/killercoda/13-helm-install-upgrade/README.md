# Exercise 13 — Helm Install, Upgrade, and Rollback

**Environment: both · ~15 minutes**

## Lab Requirements

- Helm installed and network access to the chart repository.

## Tasks

1. Add the Bitnami chart repository and update the repo cache.
2. Install the `bitnami/nginx` chart in a namespace called `exercise-13` with:
   - Release name: `web`
   - `replicaCount=2`
   - If the chart is unavailable from Bitnami, use another nginx chart but keep the release name, namespace, and values.
3. Verify the release is deployed and 2 Pods are running.
4. Upgrade the release to `replicaCount=3`.
5. Check the release history and confirm there are 2 revisions.
6. Roll back to revision 1.
7. Verify the replica count is back to 2.

## Cleanup

```bash
bash reset.sh
```
