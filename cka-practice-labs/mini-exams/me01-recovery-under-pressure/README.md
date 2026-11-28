# Recovery under pressure

**Level 4 · 60 minutes · 100 points · Environment: kubeadm-VMs**

This mini-exam presents five independent incidents on the same three-node
kubeadm cluster. Each task has its own namespace. The worker involved in Task 1
is recorded in `node.txt` when `setup.sh` runs; use that file rather than
guessing a node name.

Run all commands from the control-plane node. Unless a task explicitly allows
it, do not delete and recreate Deployments, and do not change their images or
replica counts.

## Task

The exam is worth 100 points. The suggested time limit is 60 minutes. Tasks are
independent, so you may solve them in any order; `validate.sh` reports one score
per task.

1. **Node health — 25 points.** Namespace `cka-me01-node` contains Pod `probe`,
   pinned to the worker named in `node.txt`. That worker does not report
   `Ready`, and `probe` cannot be scheduled on it. Restore the worker so that:
   - the worker named in `node.txt` reports the `Ready` condition `True`;
   - kubelet is `active` and `enabled` on that worker, so the node returns after
     a reboot without manual action;
   - Pod `probe` is `Running` and its `.spec.nodeName` equals the node name in
     `node.txt`.

2. **Scheduling — 20 points.** Namespace `cka-me01-sched` contains Deployment
   `pending`. The kube-scheduler static Pod is not serving, so `pending` never
   becomes Ready. Restore scheduling so that:
   - the kube-scheduler static Pod in `kube-system` is `Ready`;
   - Deployment `pending` is `1/1` Ready.
   Keep the scheduler as a kubeadm static Pod; do not replace it with a normal
   Pod or with a manually scheduled workload.

3. **Service reachability — 20 points.** Namespace `cka-me01-svc` contains
   Deployment `web` (2 replicas, nginx), Pod `client`, and Service `web`. The
   `web` pods are Running and Ready, but `client` cannot obtain an HTTP response
   from `web.cka-me01-svc.svc.cluster.local`. Restore the Service so that:
   - both `web` pods are published as ready endpoints of Service `web`;
   - from Pod `client`, `curl -fsS http://web.cka-me01-svc.svc.cluster.local/`
     returns HTTP 200;
   - Deployment `web` still runs `nginx:1.27-alpine` with 2 replicas.

4. **RBAC — 15 points.** Namespace `cka-me01-rbac` contains ServiceAccount
   `report-runner`, Deployment `reporter`, Role `pod-reader`, and a RoleBinding.
   `reporter` cannot list Pods and logs `REPORT_FORBIDDEN`. Make the workload
   succeed with least privilege:
   - ServiceAccount `report-runner` can `get` and `list` Pods in namespace
     `cka-me01-rbac`;
   - the same ServiceAccount cannot `get` Secrets in that namespace;
   - Deployment `reporter` logs `REPORT_OK`.
   Do not grant permissions outside this namespace and do not broaden the Role
   beyond Pods `get`/`list`.

5. **Storage — 20 points.** Namespace `cka-me01-storage` contains
   PersistentVolume `data-pv` (1Gi, local), PersistentVolumeClaim `data`, and
   Deployment `writer`. PVC `data` never binds and `writer` never starts. Make
   the workload run:
   - PVC `data` is `Bound`;
   - Deployment `writer` is `1/1` Ready;
   - the file `/data/ready` inside the `writer` Pod contains `ready`;
   - PersistentVolume `data-pv` keeps its 1Gi capacity.
   Do not delete or resize PersistentVolume `data-pv`. Keep Deployment `writer`
   unchanged, including its PVC name and its `disk=ssd` node selector.

## Prerequisites

- The three-node Vagrant lab: one kubeadm control-plane node and at least one
  worker.
- All commands run from the control-plane node.
- Passwordless SSH and `sudo` from the control-plane node to the worker.
- `kubectl`, `ssh`, `sudo` and `timeout` in `PATH`.
- Internet access from the cluster to pull `nginx:1.27-alpine`,
  `busybox:1.36`, `curlimages/curl:8.10.1` and `alpine/k8s:1.36.2`.
- This exercise stops kubelet and edits the kube-scheduler static Pod. Never run
  it on a production cluster.

## Workflow

```bash
bash setup.sh      # prepare the scenario
cat README.md      # solve the task here
bash validate.sh   # run until every check passes
bash reset.sh      # clean up (even if unsolved)
```
