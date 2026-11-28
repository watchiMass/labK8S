# Solution — RBAC scoped to a namespace

> Read this after attempting the exercise.

## Symptom

`dev-alice` is a Kubernetes user (external identity, not a
ServiceAccount) and has no rights. Every access attempt returns
`Error from server (Forbidden)`, including reading the Pods in its
namespace `cka-a01`, even though the application runs there normally.

## Diagnosis

First check what the user can do, and what already exists:

```bash
kubectl auth can-i --list --as=dev-alice -n cka-a01
kubectl get role,rolebinding -n cka-a01
kubectl get clusterrolebinding -o wide | grep -i alice
```

`kubectl auth can-i --list` displays the effective rules of the
impersonated identity. Here the list is empty: no Role or RoleBinding
grants it any right. We also verify that the targeted objects exist:

```bash
kubectl -n cka-a01 get configmap app-config
kubectl -n cka-a01 get secret app-secret
```

The `--as=dev-alice` option uses **impersonation**: the administrator
asks the API to respond "as if" the request came from `dev-alice`.
This is the standard way to test authorizations without having the
user's credentials.

## Fix

### Imperative method

```bash
kubectl -n cka-a01 create role pod-reader \
  --verb=get,list \
  --resource=pods

kubectl -n cka-a01 create rolebinding alice-pod-reader \
  --role=pod-reader \
  --user=dev-alice
```

### Declarative method

```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: pod-reader
  namespace: cka-a01
rules:
  - apiGroups: [""]
    resources: ["pods"]
    verbs: ["get", "list"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: alice-pod-reader
  namespace: cka-a01
subjects:
  - kind: User
    name: dev-alice
    apiGroup: rbac.authorization.k8s.io
roleRef:
  kind: Role
  name: pod-reader
  apiGroup: rbac.authorization.k8s.io
```

```bash
kubectl apply -f role-and-binding.yaml
```

Important points:

- A **Role** is limited to one namespace. Its rules apply only to the
  resources of that namespace (here `pods`).
- A **RoleBinding** grants the permissions of the Role to a subject (User,
  Group or ServiceAccount) *in that namespace*.
- To grant a right on a cluster-scoped resource (Node, PV,
  Namespace…) or in all namespaces, you need a **ClusterRole** bound by
  a **ClusterRoleBinding** (see exercise A02). Here, a RoleBinding is enough
  and avoids any spillover outside `cka-a01`.
- The principle of least privilege requires granting only `get` and `list`
  on `pods`: no `watch`, no `create`, no `delete`, and nothing on `secrets`.

## Verification

```bash
kubectl auth can-i get pods    --as=dev-alice -n cka-a01   # yes
kubectl auth can-i list pods   --as=dev-alice -n cka-a01   # yes
kubectl auth can-i get secrets --as=dev-alice -n cka-a01   # no
kubectl auth can-i create pods --as=dev-alice -n cka-a01   # no
kubectl auth can-i delete pods --as=dev-alice -n cka-a01   # no
kubectl auth can-i list pods   --as=dev-alice -n default   # no
```

Also check the objects:

```bash
kubectl -n cka-a01 get role pod-reader -o yaml
kubectl -n cka-a01 get rolebinding alice-pod-reader -o yaml
```

The `roleRef` must point to the Role `pod-reader` and the subject must be
`kind: User`, `name: dev-alice`.

## Why this is realistic

- In production, developers rarely get cluster-wide rights:
  you create one Role and one RoleBinding per namespace and per team.
- A classic mistake is to create a ClusterRoleBinding "to make it work":
  the user then gets the same rights in all namespaces. The validator detects
  this by testing access in `default`.
- Testing with `--as` lets you validate an RBAC policy without handling the
  user's real credentials, exactly as the validator does.
