# Solution — Cluster-wide Node access for a ServiceAccount

> Read this after attempting the exercise.

## Symptom

The inventory workload runs under the identity
`system:serviceaccount:cka-a02:node-inventory`. Every attempt to list the
Nodes fails with `Error from server (Forbidden)`:

```bash
kubectl auth can-i list nodes \
  --as=system:serviceaccount:cka-a02:node-inventory
# no
```

## Diagnosis

```bash
kubectl -n cka-a02 get serviceaccount node-inventory
kubectl auth can-i --list \
  --as=system:serviceaccount:cka-a02:node-inventory
kubectl get clusterrole,clusterrolebinding | grep -i node
```

`kubectl auth can-i --list` shows no rule: the ServiceAccount
has no bound role. Also check that no RoleBinding is lying around in the
namespace:

```bash
kubectl -n cka-a02 get rolebinding
```

A key point: **Nodes is a cluster-scoped resource**. A Role and a
RoleBinding defined in `cka-a02` cannot grant any right on Nodes,
even if the RoleBinding is correct. You therefore need a **ClusterRole** and
a **ClusterRoleBinding**.

## Fix

### Imperative method

```bash
kubectl create clusterrole node-lister \
  --verb=get,list,watch \
  --resource=nodes

kubectl create clusterrolebinding node-inventory \
  --clusterrole=node-lister \
  --serviceaccount=cka-a02:node-inventory
```

### Declarative method

```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: node-lister
rules:
  - apiGroups: [""]
    resources: ["nodes"]
    verbs: ["get", "list", "watch"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: node-inventory
subjects:
  - kind: ServiceAccount
    name: node-inventory
    namespace: cka-a02
roleRef:
  kind: ClusterRole
  name: node-lister
  apiGroup: rbac.authorization.k8s.io
```

```bash
kubectl apply -f clusterrole-and-binding.yaml
```

### Obtain a token and prove access

```bash
TOKEN=$(kubectl create token node-inventory -n cka-a02)
kubectl --token="$TOKEN" get nodes
```

`kubectl create token` uses the **TokenRequest** API (Kubernetes 1.24+) and
issues a JWT with a limited lifetime (one hour by default). This token is
never stored in a Secret. The old method consisted of reading the Secret
`node-inventory-token-xxxxx` associated with the ServiceAccount.

With the current kubeconfig context, the server and certificate authority
are already known; `--token` only replaces authentication. You can also
rebuild a complete kubeconfig if needed:

```bash
kubectl config set-credentials node-inventory --token="$TOKEN"
kubectl --user=node-inventory get nodes
```

## Verification

```bash
kubectl auth can-i list  nodes --as=system:serviceaccount:cka-a02:node-inventory  # yes
kubectl auth can-i get   nodes --as=system:serviceaccount:cka-a02:node-inventory  # yes
kubectl auth can-i watch nodes --as=system:serviceaccount:cka-a02:node-inventory  # yes
kubectl auth can-i get secrets --as=system:serviceaccount:cka-a02:node-inventory -n cka-a02  # no
kubectl auth can-i list pods   --as=system:serviceaccount:cka-a02:node-inventory -n cka-a02  # no
kubectl auth can-i delete nodes --as=system:serviceaccount:cka-a02:node-inventory            # no
```

Then with the real token:

```bash
TOKEN=$(kubectl create token node-inventory -n cka-a02)
kubectl --token="$TOKEN" get nodes
```

## Why this is realistic

- Inventory, monitoring or discovery agents (for example a
  DaemonSet that inventories the nodes) need to read the Nodes, a
  cluster-scoped resource, without being able to read Secrets.
- The classic mistake is to create a Role/RoleBinding in the namespace: the
  RoleBinding is valid but grants nothing on Nodes. The diagnosis
  `auth can-i --list` shows an empty set and points you to the
  cluster-scoped scope.
- The ClusterRoleBinding is the only object that grants a right to an identity
  outside a namespace. Least privilege means limiting the verbs to
  `get`, `list`, `watch` and the resource to `nodes`.
