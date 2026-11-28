# Install a CNI with NetworkPolicy Enforcement

**Environment: both · ~12 minutes**

> Requires a CNI that enforces NetworkPolicy; Cilium works.

## Lab Requirements

- A disposable Kubernetes cluster with no conflicting CNI installation.
- The CNI must support Pod-to-Pod communication and enforce Kubernetes NetworkPolicies.
- Flannel alone does not enforce NetworkPolicies; use Calico or another enforcing CNI.
- Do not install Calico on top of another active CNI or on a shared cluster.
- The manifests are pinned to Calico v3.28.2. If your Kubernetes version is newer, use a supported Calico version.

## Tasks

1. Install Calico v3.28.2 from `https://raw.githubusercontent.com/projectcalico/calico/v3.28.2/manifests/calico.yaml`.
2. Check the cluster's Pod CIDR and adjust `CALICO_IPV4POOL_CIDR` in the manifest if needed.
3. Wait until Calico is ready on every node.
4. Run `bash validate.sh`. It creates temporary frontend, backend, and attacker Pods and checks that frontend traffic is allowed while attacker traffic is blocked by a NetworkPolicy.

## Cleanup

```bash
bash reset.sh
```
