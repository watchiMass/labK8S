# Helm release lifecycle

**Level 2 · 10 minutes · 85 points · Environment: both**

A local Helm chart is provided in `chart/`. It deploys a small nginx
frontend (one replica, image `nginx:1.27-alpine`, Service on port 80) and
takes the replica count from its `values.yaml`. Namespace `cka-a07` already
exists.

## Task

Manage the release through its full lifecycle with Helm.

Requirements:

1. Install release `storefront` in namespace `cka-a07` from the local chart
   with **2 replicas**.
2. Upgrade the release to **3 replicas**.
3. Roll the release back to **revision 1**.
4. Leave the release healthy with the final state:
   - the release is `deployed` in `cka-a07`;
   - its history contains at least 3 revisions;
   - its current revision is 3;
   - its values set `replicaCount` to 2;
   - Deployment `storefront` is Ready with 2/2 replicas running
     `nginx:1.27-alpine`.
5. Do not edit the chart templates to hardcode the replica count, and do not
   bypass Helm by scaling the Deployment manually.

Only the Helm and Kubernetes documentation may be used.

## Prerequisites

- Helm 3 installed (`helm version`).
- `kubectl` configured against the cluster.
- Image `nginx:1.27-alpine` must be pullable.

## Workflow

```bash
bash setup.sh      # prepare the scenario
cat README.md      # solve the task here
bash validate.sh   # run until every check passes
bash reset.sh      # clean up (even if unsolved)
```
