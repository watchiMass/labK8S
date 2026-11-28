# Cluster-wide node access for a ServiceAccount

**Level 1 · 7 minutes · 50 points · Environment: both**

Namespace `cka-a02` contains a ServiceAccount named `node-inventory`. An
inventory workload runs under this identity and needs to read Nodes across the
whole cluster. The ServiceAccount currently has no permissions.

## Task

1. Create a ClusterRole named `node-lister` that grants only `get`, `list` and
   `watch` on `nodes` in the core API group.
2. Create a ClusterRoleBinding named `node-inventory` that binds the
   ClusterRole `node-lister` to the ServiceAccount `node-inventory` in
   namespace `cka-a02`.
3. The ServiceAccount must be able to get, list and watch Nodes cluster-wide.
4. The ServiceAccount must **not** be able to:
   - get Secrets in `cka-a02`;
   - list Pods in `cka-a02`;
   - create or delete Nodes.
5. Produce a token for the ServiceAccount and prove that it can list Nodes:

   ```bash
   kubectl create token node-inventory -n cka-a02
   ```

   The token is short-lived; you only need to demonstrate the access, you do
   not have to store it in a file.

6. Do not bind `cluster-admin` or any other broad role.

## Prerequisites

- Kubernetes 1.24 or later (`kubectl create token` uses the TokenRequest API).
- Administrative credentials on the cluster; impersonation (`--as`) is used to
  verify the permissions. No external identity provider is required.

## Workflow

```bash
bash setup.sh      # prepare the scenario
cat README.md      # solve the task here
bash validate.sh   # run until every check passes
bash reset.sh      # clean up (even if unsolved)
```
