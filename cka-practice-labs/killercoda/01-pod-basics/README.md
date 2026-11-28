# Exercise 01 — Pod Basics

**Environment: both · ~10 minutes**

## Tasks

1. Create a namespace called `exercise-01`.
2. Create a Pod named `web` in `exercise-01` with:
   - Image: `nginx:1.27`
   - Labels: `app=web`, `tier=frontend`
   - Requests: `64Mi` memory, `100m` CPU
   - Limits: `128Mi` memory, `250m` CPU
3. Verify the Pod is running and has the correct labels.
4. Display the Pod's IP address with `-o wide`.
5. Add the label `version=v1` to the running Pod.
6. Remove the `tier` label from the Pod.

## Cleanup

```bash
bash reset.sh
```
