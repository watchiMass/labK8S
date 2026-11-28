# Custom resource and operator

**Level 2 · 12 minutes · 85 points · Environment: both**

The directory `operator/` contains a complete but uninstalled operator bundle:

- a CustomResourceDefinition for `widgets.example.com`;
- the ServiceAccount, Role and RoleBinding used by the controller;
- a ConfigMap holding the reconciliation script;
- a Deployment running a small controller image;
- a sample custom resource.

Namespace `cka-a09` already exists. The controller is intentionally simple: it
lists Widgets every two seconds and materialises each one as a ConfigMap named
`widget-<name>` with `data.message` taken from `spec.message`.

## Task

Install and use the operator.

Requirements:

1. The CRD `widgets.example.com` is installed and reports the `Established`
   condition.
2. In namespace `cka-a09`, the ServiceAccount, Role and RoleBinding named
   `widget-operator` exist.
3. Deployment `widget-operator` is Ready with 1/1 replica.
4. Custom resource `sample` of kind `Widget` exists in namespace `cka-a09`
   with `spec.message: hello`.
5. ConfigMap `widget-sample` exists in namespace `cka-a09` with
   `data.message: hello`, produced by the controller from the Widget.
6. Do not modify the reconciliation script or the RBAC to hardcode the
   ConfigMap content, and do not create `widget-sample` by hand.

Only the Kubernetes documentation may be used.

## Prerequisites

- `kubectl` configured against the cluster.
- Namespace `cka-a09` (created by `setup.sh`).
- Image `alpine/k8s:1.36.2` must be pullable.

## Workflow

```bash
bash setup.sh      # prepare the scenario
cat README.md      # solve the task here
bash validate.sh   # run until every check passes
bash reset.sh      # clean up (even if unsolved)
```
