# Catalog rollout blocked

**Level 1 · 6 minutes · 50 points · Environment: both**

Namespace `cka-t04` contains Deployment `catalog` with 2 replicas. The rollout
does not complete and no replica becomes available.

## Task

Complete the rollout of Deployment `catalog`:

1. `catalog` must run the approved image `nginx:1.27-alpine`.
2. The rollout must complete with 2 ready replicas out of 2.
3. Keep exactly 2 replicas.
4. Do not create a new Deployment; update `catalog` in place.

## Prerequisites

- A working Kubernetes cluster whose nodes can pull images.
- Internet access (or a registry mirror) so that `nginx:1.27-alpine` can be
  pulled.

## Workflow

```bash
bash setup.sh      # prepare the scenario
cat README.md      # solve the task here
bash validate.sh   # run until every check passes
bash reset.sh      # clean up (even if unsolved)
```
