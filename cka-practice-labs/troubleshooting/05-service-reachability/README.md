# Service reachability

**Level 2 · 10 minutes · 85 points · Environment: both**

Namespace `cka-t05` contains:

- Deployment `web` (2 replicas, `nginx:1.27-alpine`) and Service `web`
  (`ClusterIP`, port 80);
- Pod `client`, used to test connectivity.

The two `web` pods are Running and Ready, but requests from `client` to
`http://web.cka-t05.svc.cluster.local/` time out.

## Task

Restore Service `web` so that it routes traffic to both `web` pods on their
HTTP port.

Requirements:

1. Service `web` must stay named `web`, of type `ClusterIP`, exposing port 80.
2. Its ClusterIP must not change.
3. Both `web` pods must be published as ready endpoints of the Service.
4. From pod `client`, this command must succeed and return HTTP 200:

   ```bash
   curl -fsS http://web.cka-t05.svc.cluster.local/
   ```

5. Do not modify the `web` Deployment, its pods, or pod `client`.

Only the Kubernetes documentation may be used.

## Prerequisites

- Kubernetes 1.27 or later (EndpointSlice API).
- A CNI plugin. No NetworkPolicy is involved.
- Images `nginx:1.27-alpine` and `curlimages/curl:8.10.1` must be pullable.

## Workflow

```bash
bash setup.sh      # prepare the scenario
cat README.md      # solve the task here
bash validate.sh   # run until every check passes
bash reset.sh      # clean up (even if unsolved)
```
