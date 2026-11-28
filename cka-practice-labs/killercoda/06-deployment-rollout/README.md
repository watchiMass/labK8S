# Exercise 06 — Deployment Rolling Update and Rollback

**Environment: both · ~12 minutes**

## Tasks

1. Create a namespace called `exercise-06`.
2. Create a Deployment named `webapp` in `exercise-06` with:
   - 3 replicas
   - Image `nginx:1.28`
   - Strategy `RollingUpdate` with `maxSurge=1` and `maxUnavailable=0`
   - A `kubernetes.io/change-cause` annotation describing the change.
3. Verify all 3 replicas are running.
4. Update the image to `nginx:1.29` and set a new change cause.
5. Watch the rollout status.
6. Check the rollout history; it should contain 2 revisions.
7. Roll back to the previous version (`nginx:1.28`).
8. Verify the image is back to `nginx:1.28`.

## Cleanup

```bash
bash reset.sh
```
