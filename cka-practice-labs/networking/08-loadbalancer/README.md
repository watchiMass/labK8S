# Load balancer

**Level 2 · 12 minutes · 85 points · Environment: kubeadm-VMs**

MetalLB is installed in the cluster (`metallb-system` namespace), but no
address pool and no advertisement are configured. Namespace `cka-n08` contains:

- Deployment `web` (2 replicas, `nginx:1.27-alpine`, container port 80);
- Service `web` (`ClusterIP`, port 80 → 80).

## Task

1. Create an IPAddressPool named `lab-pool` in namespace `metallb-system` with
   the address range `192.168.56.200-192.168.56.210`.
2. Create an L2Advertisement named `lab-l2` in namespace `metallb-system` that
   advertises `lab-pool`.
3. Create Service `web-lb` in namespace `cka-n08`:
   - type `LoadBalancer`;
   - port 80 → target port 80;
   - selecting the Pods of Deployment `web`.
4. Service `web-lb` must obtain an EXTERNAL-IP inside the pool and serve the
   nginx page at `http://<external-ip>/`.

Requirements:

- Both `web` Pods must be ready endpoints of `web-lb`.
- Do not change Deployment `web` or Service `web`.
- Do not delete or reinstall MetalLB.

Only the Kubernetes documentation may be used.

## Prerequisites

- The 3-node kubeadm Vagrant lab (one control plane, two workers).
- Run every command from the control-plane node with `kubectl` configured.
- The range `192.168.56.200-192.168.56.210` must be free and in the same L2
  network as the nodes (the Vagrant host-only network `192.168.56.0/24`).
- Image `nginx:1.27-alpine` must be pullable.

## Workflow

```bash
bash setup.sh      # prepare the scenario
cat README.md      # solve the task here
bash validate.sh   # run until every check passes
bash reset.sh      # clean up (even if unsolved; MetalLB stays installed)
```
