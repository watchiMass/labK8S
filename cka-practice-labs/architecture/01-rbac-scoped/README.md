# Scoped RBAC for a developer

**Level 1 · 6 minutes · 50 points · Environment: both**

Namespace `cka-a01` contains a ConfigMap `app-config` and a Secret
`app-secret`. Developer `dev-alice` authenticates to the cluster as a
Kubernetes user (not as a ServiceAccount) and currently has no permissions at
all. She needs read-only access to Pods, limited to this namespace.

## Task

1. Create a Role named `pod-reader` in namespace `cka-a01` that grants only
   `get` and `list` on `pods` in the core API group.
2. Create a RoleBinding named `alice-pod-reader` in namespace `cka-a01` that
   binds the Role `pod-reader` to the User `dev-alice`.
3. `dev-alice` must be able to get and list Pods in `cka-a01`.
4. `dev-alice` must **not** be able to:
   - get Secrets in `cka-a01`;
   - create or delete Pods in `cka-a01`;
   - get or list Pods in any other namespace, for example `default`.
5. Do not grant cluster-wide permissions with a ClusterRoleBinding.
6. Do not modify the existing ConfigMap or Secret.

You can check the effective permissions with, for example:

```bash
kubectl auth can-i get pods --as=dev-alice -n cka-a01
```

## Prerequisites

- Kubernetes 1.27 or later.
- Administrative credentials on the cluster; impersonation (`--as`) is used to
  verify the permissions. No external identity provider is required.

## Workflow

```bash
bash setup.sh      # prepare the scenario
cat README.md      # solve the task here
bash validate.sh   # run until every check passes
bash reset.sh      # clean up (even if unsolved)
```
