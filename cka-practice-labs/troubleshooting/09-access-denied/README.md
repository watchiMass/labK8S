# Access denied

**Level 2 · 10 minutes · 85 points · Environment: both**

Namespace `cka-t09` contains ServiceAccount `report-runner` and Deployment
`reporter` (1 replica, `alpine/k8s:1.36.2`). The reporter runs under that
ServiceAccount and, every 5 seconds, executes
`kubectl get pods -n cka-t09 -o name`, printing `REPORT_OK` on success and
`REPORT_FORBIDDEN` on failure.

Its logs currently show only `forbidden` errors and `REPORT_FORBIDDEN`.

## Task

Grant ServiceAccount `report-runner` the exact permissions the reporter needs.

Requirements:

1. ServiceAccount `report-runner` must be allowed to `get` and `list` Pods in
   namespace `cka-t09`, and nowhere else.
2. It must not be allowed to read Secrets in `cka-t09` (nor any other
   resource).
3. It must not have access to Pods in other namespaces.
4. Deployment `reporter` must have 1 ready replica, and its logs must contain
   `REPORT_OK`.
5. Do not change the reporter's ServiceAccount, image or command.

Only the Kubernetes documentation may be used.

## Prerequisites

- RBAC enabled (default on kubeadm clusters).
- Image `alpine/k8s:1.36.2` must be pullable.

## Workflow

```bash
bash setup.sh      # prepare the scenario
cat README.md      # solve the task here
bash validate.sh   # run until every check passes
bash reset.sh      # clean up (even if unsolved)
```
