# Traffic isolation

**Level 3 · 15 minutes · 120 points · Environment: both**

The cluster enforces NetworkPolicies. Three namespaces model an application and
its consumers:

- `cka-t10-app`: Deployment `api` (`hashicorp/http-echo:1.0`, answer `api`,
  container port 5678) exposed by Service `api` on port 80, plus Pods `client`
  and `other` (`busybox:1.36`, `sleep 3600`);
- `cka-t10-admin`: Pod `admin` (`busybox:1.36`, `sleep 3600`);
- `cka-t10-blocked`: Pod `blocked` (`busybox:1.36`, `sleep 3600`).

Namespace `cka-t10-app` contains a `default-deny` policy (Ingress and Egress)
and a small set of selective allow policies.

Today the approved connectivity matrix is broken:

- Pod `client` cannot resolve `api.cka-t10-app.svc.cluster.local`, so it cannot
  reach `api` at all;
- Pod `admin` cannot open an HTTP connection to `api`, even though DNS works.

Pod `blocked` must not be able to reach `api` before or after the fix.

## Task

Restore the approved connectivity matrix.

Requirements:

1. From Pod `client`, this must resolve the Service ClusterIP:

   ```bash
   nslookup api.cka-t10-app.svc.cluster.local
   ```

   and this must return `api`:

   ```bash
   wget -qO- http://api.cka-t10-app.svc.cluster.local/
   ```

2. From Pod `admin`, the same two commands must succeed and return `api`.
3. From Pod `blocked`, an HTTP request to
   `http://api.cka-t10-app.svc.cluster.local/` must still fail (timeout or
   connection refused).
4. NetworkPolicy `default-deny` must remain in `cka-t10-app` and must keep
   denying both directions by default.
5. Do not modify namespace `cka-t10-blocked`, the `api` Deployment, or the
   existing `default-deny` policy. Do not delete the other allow policies.
6. Only the Kubernetes documentation may be used.

## Prerequisites

- A CNI that enforces NetworkPolicy (Calico, Cilium, ...). A plugin that ignores
  NetworkPolicy cannot be used for this exercise.
- Images `hashicorp/http-echo:1.0` and `busybox:1.36` must be pullable.

## Workflow

```bash
bash setup.sh      # prepare the scenario
cat README.md      # solve the task here
bash validate.sh   # run until every check passes
bash reset.sh      # clean up (even if unsolved)
```
