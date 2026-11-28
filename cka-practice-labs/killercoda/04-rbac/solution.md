# Solution — RBAC: Role, ClusterRole, and Bindings

## Root cause / approach

A Role applies to one namespace, a ClusterRole to the whole cluster. A RoleBinding attaches a role to a ServiceAccount in its namespace; a ClusterRoleBinding grants cluster-wide access.

## Steps

```bash
kubectl create namespace exercise-04
kubectl create serviceaccount dev-sa -n exercise-04

cat <<'EOF' | kubectl apply -f -
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata: {name: pod-manager, namespace: exercise-04}
rules:
- apiGroups: [""]
  resources: ["pods"]
  verbs: ["get", "list", "watch", "create", "delete"]
- apiGroups: [""]
  resources: ["services"]
  verbs: ["get", "list"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata: {name: dev-pod-access, namespace: exercise-04}
subjects: [{kind: ServiceAccount, name: dev-sa, namespace: exercise-04}]
roleRef: {apiGroup: rbac.authorization.k8s.io, kind: Role, name: pod-manager}
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata: {name: node-viewer}
rules:
- apiGroups: [""]
  resources: ["nodes"]
  verbs: ["get", "list"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata: {name: dev-node-access}
subjects: [{kind: ServiceAccount, name: dev-sa, namespace: exercise-04}]
roleRef: {apiGroup: rbac.authorization.k8s.io, kind: ClusterRole, name: node-viewer}
EOF
```

## Verification

```bash
kubectl auth can-i list pods -n exercise-04 --as=system:serviceaccount:exercise-04:dev-sa
kubectl auth can-i list nodes --as=system:serviceaccount:exercise-04:dev-sa
bash validate.sh
```

## Notes

The ServiceAccount cannot list Pods in `default`, nor delete services or deployments. `reset.sh` also removes the ClusterRole `node-viewer` and the ClusterRoleBinding `dev-node-access`, which are not namespaced.
