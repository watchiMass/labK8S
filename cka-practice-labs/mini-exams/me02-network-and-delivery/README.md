# Network and delivery

**Level 4 · 60 minutes · 100 points · Environment: both**

This mini-exam combines five independent tasks around Services, Ingress,
NetworkPolicy, Gateway API, Helm and RBAC. `setup.sh` installs ingress-nginx,
the Gateway API CRDs and Helm if needed, then creates the workloads and the
`chart/` directory.

The ingress HTTP NodePort and a node IP are recorded in `nodeport.txt` and
`nodeip.txt`.

## Task

The exam is worth 100 points; the suggested limit is 60 minutes. Tasks are
independent.

1. **Ingress — 20 points.** Namespace `cka-me02-ingress` contains Deployments
   and Services `app-a` and `app-b` (`http-echo`, text `app-a`/`app-b`) and Pod
   `client`. Create Ingress `apps` with host `apps.example.com`, path `/a` →
   `app-a:80` and path `/b` → `app-b:80` (Prefix). From `client`,
   `curl -H 'Host: apps.example.com' http://<node-ip>:<node-port>/a` must return
   `app-a`, and `/b` must return `app-b`.

2. **NetworkPolicy — 25 points.** Namespace `cka-me02-netpol` contains
   Deployment/Service `api` (`http-echo`, `-text=api`), Pods `allowed` (label
   `role=client`) and `denied` (label `role=other`), and NetworkPolicy
   `default-deny` (Ingress). Create NetworkPolicy `api-allow` so that only
   `role=client` Pods can reach `api`. `allowed` must receive `api`; `denied`
   must stay blocked. Keep `default-deny`.

3. **Gateway API — 20 points.** Namespace `cka-me02-gw` contains Services
   `stable` and `canary` and Gateway `edge` (listener `http` on port 80). Create
   HTTPRoute `split` attached to `edge` (sectionName `http`), hostname
   `app.example.com`, with `/canary` → `canary:80` weight 100 and `/` → `stable:80`
   weight 90 plus `canary:80` weight 10. No Gateway controller is installed;
   the route is validated on its spec.

4. **Helm — 15 points.** Install release `storefront` in `cka-me02-helm` from
   `chart/` with 2 replicas, upgrade it to 3 replicas, then roll back to
   revision 1. Leave the release with 2 replicas and current revision 3.

5. **RBAC — 20 points.** Namespace `cka-me02-rbac` contains ServiceAccount
   `metrics-reader`, ConfigMap `metrics-config` and Secret `metrics-secret`.
   Create Role `cm-reader` (get/list ConfigMaps) and RoleBinding
   `metrics-binding` for the ServiceAccount. It must be able to get ConfigMaps
   in the namespace and must not read Secrets.

Only the Kubernetes documentation may be used.

## Prerequisites

- A killercoda/kubeadm environment with `helm`; ingress-nginx and Gateway API
  CRDs are installed by `setup.sh` if absent.
- A CNI that enforces NetworkPolicy.
- Images `hashicorp/http-echo:1.0`, `curlimages/curl:8.10.1`,
  `busybox:1.36`, `nginx:1.27-alpine` must be pullable.

## Workflow

```bash
bash setup.sh      # prepare the scenario
cat README.md      # solve the tasks here
bash validate.sh   # prints a score per task; 100/100 to pass
bash reset.sh      # clean up (even if unsolved)
```
