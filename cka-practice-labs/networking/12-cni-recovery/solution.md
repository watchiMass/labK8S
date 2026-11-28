# Solution — CNI recovery

> Read this after attempting the exercise.

## Symptom

The `probe` Pods stay in `ContainerCreating`/`Pending`: they do not get
an IP address and cannot start. The cluster and the API respond,
but the Pod network is missing. The `cilium` and `cilium-envoy` DaemonSets
as well as the `cilium-config` ConfigMap have been deleted; only the
Cilium operator and the CRDs remain.

## Diagnosis

```bash
kubectl get nodes
kubectl -n cka-n12 get pods -o wide
kubectl -n kube-system get ds
kubectl -n kube-system get pods -l k8s-app=cilium
kubectl -n kube-system get cm cilium-config
cilium status
```

- The nodes stay `Ready` (kubelet works), but new Pods
  have no IP: this is the CNI's IPAM that is missing.
- The `cilium` DaemonSet no longer exists: no agent programs the eBPF
  network on the nodes.
- Pods already created before the incident keep their network; new ones
  fail, which is typical of a missing CNI.

## Fix

The Cilium chart and operator are still installed. `cilium install`
fails with `release name check failed: cannot reuse a name that is still in
use`; you must use `cilium upgrade`, or `cilium install` only after
completely deleting the release.

```bash
cilium upgrade --set ipam.mode=kubernetes
```

The agents need to start on nodes that may still be
`NotReady` while the CNI bootstraps. Add a broad toleration to the Cilium
DaemonSets:

```bash
for ds in cilium cilium-envoy; do
  kubectl -n kube-system get daemonset "$ds" >/dev/null 2>&1 && \
    kubectl -n kube-system patch daemonset "$ds" --type=merge \
      -p '{"spec":{"template":{"spec":{"tolerations":[{"operator":"Exists"}]}}}}'
done
```

Wait for the agents to be ready:

```bash
kubectl -n kube-system rollout status daemonset/cilium --timeout=300s
kubectl -n cka-n12 rollout status deployment/probe --timeout=300s
```

## Verification

```bash
kubectl -n kube-system get ds cilium
kubectl -n cka-n12 get pods -o wide
kubectl -n cka-n12 exec deploy/probe -- \
  nslookup kubernetes.default.svc.cluster.local
```

The DaemonSet must be `3/3`, both `probe` Pods must have an IP and
be `Running`, and cluster DNS must respond. The validator also checks
that the two Pods are on different nodes and can reach each other.

## Why this is realistic

- **A CNI is not just a DaemonSet**: Cilium combines an agent per node, an
  operator, CRDs, and a ConfigMap. Deleting the agents and the configuration
  breaks IPAM and network programming without stopping the API server.
- **Existing Pods survive**: their interfaces and rules are
  already in place; only new Pods fail. This is a classic pitfall
  in production (the cluster "seems" to work).
- **`cilium install` is not idempotent** when the release still exists:
  `cilium upgrade` is the correct command to reapply the chart.
- **Bootstrap toleration**: while the nodes are `NotReady`, the Cilium
  agents must be able to schedule themselves despite the taints, otherwise the
  CNI never starts (chicken and egg).
