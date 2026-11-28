# Orders API restart loop

**Level 1 · 7 minutes · 50 points · Environment: both**

Namespace `cka-t03` contains ConfigMap `orders-config` and Deployment
`orders-api` (1 replica, image `busybox:1.36`). The `orders-api` Pod keeps
exiting and restarting instead of staying up.

## Task

Fix Deployment `orders-api` so that it serves normally:

1. Deployment `orders-api` must report 1 ready replica and its Pod must be
   `Ready`.
2. The logs of the current Pod must contain the line `orders-api started`.
3. ConfigMap `orders-config` must remain unchanged: key `application.conf`
   must still have the value `mode=production`.
4. Do not modify the ConfigMap; correct the Deployment instead.

## Prerequisites

- A working Kubernetes cluster with the default scheduler and kubelet.
- Image `busybox:1.36` must be pullable.

## Workflow

```bash
bash setup.sh      # prepare the scenario
cat README.md      # solve the task here
bash validate.sh   # run until every check passes
bash reset.sh      # clean up (even if unsolved)
```
