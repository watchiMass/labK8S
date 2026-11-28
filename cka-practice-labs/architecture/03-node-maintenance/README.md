# Worker node maintenance

**Level 1 · 7 minutes · 50 points · Environment: kubeadm-VMs**

Namespace `cka-a03` runs Deployment `web` (4 replicas of
`nginx:1.27-alpine`). Its Pods are spread across the workers with a
`topologySpreadConstraints` rule (`maxSkew: 1`, topology key
`kubernetes.io/hostname`, `whenUnsatisfiable: DoNotSchedule`) and the
Deployment is currently 4/4 Ready.

The name of the worker that must enter maintenance is recorded in `node.txt`
by `setup.sh`.

## Task

1. Read the worker name from `node.txt`.
2. Make that worker unschedulable.
3. Evict every workload Pod of namespace `cka-a03` from the worker. Pods
   managed by DaemonSets may stay.
4. The application must remain healthy: Deployment `web` must stay at 4/4
   Ready and all its Pods must run on the other worker(s).
5. Do not scale the Deployment, do not change its image, and do not delete or
   recreate it.
6. Do not delete the Node object, and leave the worker unschedulable at the
   end of the exercise. Do not uncordon it.

## Prerequisites

- The 3-node kubeadm Vagrant lab (one control plane, at least two workers).
- Run the commands on the control-plane node with `kubectl` configured.
- Image `nginx:1.27-alpine` must be pullable.

## Workflow

```bash
bash setup.sh      # prepare the scenario
cat README.md      # solve the task here
bash validate.sh   # run until every check passes
bash reset.sh      # clean up (even if unsolved) and uncordon the worker
```
