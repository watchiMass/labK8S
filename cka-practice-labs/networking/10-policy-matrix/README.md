# Policy matrix

**Level 3 · 15 minutes · 120 points · Environment: both**

Four namespaces model a small application:

- `cka-n10-front` — Pod `front` (`busybox`), a front-end client;
- `cka-n10-api` — Deployment/Service `api` (`hashicorp/http-echo`,
  `-text=api`, Service port 80 → container port 5678) and Pod `api-client`
  (`busybox`);
- `cka-n10-db` — Deployment/Service `db` (`hashicorp/http-echo`,
  `-listen=:5432 -text=db`, Service port 5432 → container port 5432) and Pod
  `db-client` (`busybox`);
- `cka-n10-ops` — Pod `ops` (`busybox`).

Each namespace already contains a NetworkPolicy named `default-deny` that
denies all ingress and egress traffic.

## Task

Implement the approved access matrix by adding NetworkPolicies. Keep every
`default-deny` policy in place.

1. Pod `front` in `cka-n10-front` may reach Service `api` on port 80.
2. Pod `api-client` in `cka-n10-api` may reach Service `db` on port 5432.
3. Pod `ops` in `cka-n10-ops` may reach both `api` on port 80 and `db` on
   port 5432.
4. Pod `front` must not reach `db`, and Pod `db-client` must not reach `api`.
5. Every client Pod (`front`, `api-client`, `db-client`, `ops`) must be able to
   resolve cluster DNS names, for example
   `kubernetes.default.svc.cluster.local`.
6. All traffic that is not explicitly allowed above must remain denied. In
   particular, `api` may only be reached from `cka-n10-front` and
   `cka-n10-ops`, and `db` only from `cka-n10-api` and `cka-n10-ops`.

Use the Service names `api.cka-n10-api.svc.cluster.local` (port 80) and
`db.cka-n10-db.svc.cluster.local` (port 5432).

Do not modify the Deployments, the Services, the client Pods or the
`default-deny` policies.

Only the Kubernetes documentation may be used.

## Prerequisites

- Kubernetes 1.25 or later.
- A CNI plugin that enforces NetworkPolicy (Calico, Cilium, Antrea, ...).
- Images `hashicorp/http-echo:1.0` and `busybox:1.36` must be pullable.

## Workflow

```bash
bash setup.sh      # prepare the scenario
cat README.md      # solve the task here
bash validate.sh   # run until every check passes
bash reset.sh      # clean up (even if unsolved)
```
