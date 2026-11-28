# Ingress policy

**Level 2 · 10 minutes · 85 points · Environment: both**

Namespace `cka-n05` contains:

- Deployment `api` (`hashicorp/http-echo`, `-text=api`) exposed by Service `api`
  on port 80 (container port 5678);
- Pod `frontend`, labelled `role=frontend` (busybox, idle);
- Pod `other`, labelled `role=other` (busybox, idle).

Namespace `cka-n05-mon` is labelled `access=monitoring` and contains:

- Pod `monitor`, labelled `access=monitoring` (busybox, idle);
- Pod `intruder`, labelled `access=none` (busybox, idle).

Inbound connections to the Pods of namespace `cka-n05` are currently denied by
the existing NetworkPolicy `default-deny`. No other NetworkPolicy exists.

## Task

Create a NetworkPolicy named `api-allow` in namespace `cka-n05` so that:

1. Only these clients can open a connection to Service `api` on port 80:
   - Pod `frontend` in namespace `cka-n05`;
   - Pods labelled `access=monitoring` running in a namespace labelled
     `access=monitoring`.
2. Pod `other` in `cka-n05` and Pod `intruder` in `cka-n05-mon` must stay
   unable to open an HTTP connection to `api`.
3. NetworkPolicy `default-deny` must remain in place.
4. Do not modify or delete the Deployments, the Pods, the Services, or the
   namespaces.

Only the Kubernetes documentation may be used.

## Prerequisites

- Kubernetes 1.27 or later.
- A CNI plugin that enforces NetworkPolicy (for example Calico or Cilium).
- Images `hashicorp/http-echo:1.0` and `busybox:1.36` must be pullable.

## Workflow

```bash
bash setup.sh      # prepare the scenario
cat README.md      # solve the task here
bash validate.sh   # run until every check passes
bash reset.sh      # clean up (even if unsolved)
```
