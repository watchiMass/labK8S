# Ingress routing

**Level 1 · 8 minutes · 50 points · Environment: both**

The cluster runs the ingress-nginx controller. Namespace `cka-n04` contains:

- Deployment `app-a` and Service `app-a` (port 80 → 5678), running
  `hashicorp/http-echo:1.0` with `-text=app-a`;
- Deployment `app-b` and Service `app-b` (port 80 → 5678), running
  `hashicorp/http-echo:1.0` with `-text=app-b`;
- Pod `client` (`curlimages/curl:8.10.1`).

The controller's HTTP NodePort and a reachable node IP are recorded in
`nodeport.txt` and `nodeip.txt` in this directory.

No Ingress exists yet.

## Task

Create an Ingress named `apps` in namespace `cka-n04` that routes traffic for
host `apps.example.com`:

1. Path `/a` uses prefix matching and sends traffic to Service `app-a` on
   port 80.
2. Path `/b` uses prefix matching and sends traffic to Service `app-b` on
   port 80.
3. From Pod `client`, these commands must return `app-a` and `app-b`
   respectively:

   ```bash
   curl -fsS -H 'Host: apps.example.com' http://<node-ip>:<node-port>/a
   curl -fsS -H 'Host: apps.example.com' http://<node-ip>:<node-port>/b
   ```

   using the values in `nodeip.txt` and `nodeport.txt`.
4. Do not modify the `app-a`/`app-b` Deployments or Services, or the `client`
   Pod.

Only the Kubernetes documentation may be used.

## Prerequisites

- Kubernetes 1.27 or later.
- The ingress-nginx controller (installed by `setup.sh` if missing).
- Images `hashicorp/http-echo:1.0` and `curlimages/curl:8.10.1` must be
  pullable.
- The node IP used for testing must be reachable from Pods.

## Workflow

```bash
bash setup.sh      # prepare the scenario
cat README.md      # solve the task here
bash validate.sh   # run until every check passes
bash reset.sh      # clean up (even if unsolved)
```
