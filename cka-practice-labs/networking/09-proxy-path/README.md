# Proxy path

**Level 2 · 10 minutes · 85 points · Environment: both**

`kube-proxy` currently runs in **iptables** mode. Namespace `cka-n09` contains:

- Deployment `web` (1 replica, `nginx:1.27-alpine`, container port 80) exposed
  by Service `web` (`ClusterIP`, port 80);
- Pod `client` (busybox), used to test connectivity.

## Task

Switch `kube-proxy` to **IPVS** mode while keeping the existing Service
reachable.

1. Load the kernel modules required by the IPVS proxier on every node, **before**
   restarting `kube-proxy`.
2. Set `mode` to `ipvs` in the `kube-proxy` ConfigMap of namespace
   `kube-system`.
3. Restart the `kube-proxy` DaemonSet and make sure every `kube-proxy` Pod is
   Ready on every node.
4. From Pod `client`, `http://web.cka-n09.svc.cluster.local/` must still return
   the nginx page.
5. Write the single word `ipvs` to a file named `mode.txt` in this exercise
   directory.

Requirements:

- Do not modify Deployment `web`, Service `web`, or Pod `client`.
- Leave `kube-proxy` in IPVS mode at the end of the exercise.

Only the Kubernetes documentation may be used.

## Prerequisites

- Kubernetes 1.27 or later with `kube-proxy` deployed as a DaemonSet and a
  `kube-proxy` ConfigMap in `kube-system`.
- Root or `sudo` on every node to load kernel modules.
- Images `nginx:1.27-alpine` and `busybox:1.36` must be pullable.

## Workflow

```bash
bash setup.sh      # prepare the scenario
cat README.md      # solve the task here
bash validate.sh   # run until every check passes
bash reset.sh      # clean up (even if unsolved) and restore iptables mode
```
