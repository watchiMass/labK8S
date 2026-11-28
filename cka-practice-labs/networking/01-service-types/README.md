# Service types

**Level 1 · 7 minutes · 50 points · Environment: both**

Namespace `cka-n01` contains a Deployment `web` (2 replicas,
`nginx:1.27-alpine`, container port 80) and two client Pods: `client`
(`curlimages/curl:8.10.1`) and `dns-client` (`busybox:1.36`). The `web` Pods
carry the label `app=web`. No Service exists yet.

## Task

Create three Services in namespace `cka-n01`, all selecting the Pods of
Deployment `web` and publishing them on port 80:

1. `web-cluster`: type `ClusterIP`, port 80 targeting container port 80.
2. `web-node`: type `NodePort`, port 80 targeting container port 80, with
   `nodePort: 30080`.
3. `web-headless`: headless Service (`clusterIP: None`), port 80 targeting
   container port 80.

Requirements:

- All three Services must publish both `web` Pods as ready endpoints.
- From Pod `client`, this command must return the nginx welcome page (HTTP 200):

  ```bash
  curl -fsS http://web-cluster.cka-n01.svc.cluster.local/
  ```

- From Pod `client`, the node port must also return the nginx page:

  ```bash
  curl -fsS http://<node-ip>:30080/
  ```

  where `<node-ip>` is the InternalIP of any node
  (`kubectl get nodes -o wide`).

- From Pod `dns-client`, the headless Service name must resolve to both `web`
  Pod IPs:

  ```bash
  nslookup web-headless.cka-n01.svc.cluster.local
  ```

- Do not modify the Deployment, its Pods, or the two client Pods.

Only the Kubernetes documentation may be used.

## Prerequisites

- Kubernetes 1.27 or later.
- A CNI plugin. No NetworkPolicy is involved.
- Images `nginx:1.27-alpine`, `curlimages/curl:8.10.1` and `busybox:1.36` must
  be pullable.
- Node port 30080 must be free on the cluster nodes.

## Workflow

```bash
bash setup.sh      # prepare the scenario
cat README.md      # solve the task here
bash validate.sh   # run until every check passes
bash reset.sh      # clean up (even if unsolved)
```
