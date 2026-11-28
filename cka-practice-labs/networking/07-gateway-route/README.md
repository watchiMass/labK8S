# Gateway route

**Level 2 · 12 minutes · 85 points · Environment: both**

The Gateway API CRDs are installed. No Gateway controller is running, so routes
are validated from their specification rather than through a data plane.

Namespace `cka-n07` contains:

- Deployment `stable` (`hashicorp/http-echo`, `-text=stable`) exposed by
  Service `stable` on port 80 (container port 5678);
- Deployment `canary` (`hashicorp/http-echo`, `-text=canary`) exposed by
  Service `canary` on port 80 (container port 5678);
- Gateway `edge` (`gatewayClassName: example`) with a single HTTP listener
  named `http` on port 80.

## Task

Create an HTTPRoute named `split` in namespace `cka-n07` that:

1. Attaches to Gateway `edge`, listener `http`.
2. Matches the hostname `app.example.com`.
3. Sends every request whose path starts with `/canary` to Service `canary`
   with 100% of the traffic.
4. Sends requests whose path starts with `/` to Service `stable` with weight
   90 and Service `canary` with weight 10.

Requirements:

- Both rules use a path prefix match.
- Backend Services are referenced on port 80.
- Do not install or configure a Gateway controller.
- Do not modify the Gateway, the Deployments, or the Services.

Only the Kubernetes documentation may be used.

## Prerequisites

- Kubernetes 1.27 or later.
- Gateway API v1 CRDs (`HTTPRoute`, `Gateway`), installed by `setup.sh`.
- Images `hashicorp/http-echo:1.0` must be pullable.

## Workflow

```bash
bash setup.sh      # prepare the scenario
cat README.md      # solve the task here
bash validate.sh   # run until every check passes
bash reset.sh      # clean up (even if unsolved; CRDs stay installed)
```
