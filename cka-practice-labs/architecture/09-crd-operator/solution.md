# Solution — CRD and operator

> Read this after attempting the exercise.

## Symptom

The `operator/` bundle is not installed: the CRD `widgets.example.com`
does not exist, so the API rejects `Widget` objects. The Deployment
`widget-operator` does not exist either, and no `widget-sample` ConfigMap
is produced.

## Diagnosis

```bash
kubectl get crd widgets.example.com
kubectl -n cka-a09 get deployment,serviceaccount,role,rolebinding
kubectl -n cka-a09 get configmaps
ls -l operator/
```

We also check the contents of the bundle:

```bash
sed -n '1,80p' operator/crd.yaml
sed -n '1,120p' operator/rbac.yaml
sed -n '1,120p' operator/script-configmap.yaml
sed -n '1,120p' operator/deployment.yaml
cat operator/widget-sample.yaml
```

The order of the files matters: if the CRD is not yet *Established*,
the API does not know the `Widget` kind and `kubectl apply -f operator/` may
fail on `widget-sample.yaml`.

## Fix

### 1. Install the CRD first

```bash
kubectl apply -f operator/crd.yaml
kubectl wait --for=condition=Established crd/widgets.example.com --timeout=60s
kubectl get crd widgets.example.com
```

`kubectl get crd` must show `Established`. The CRD registers the group
`example.com`, the version `v1`, the kind `Widget`, the `Namespaced` scope and a
minimal schema with `spec.message` of type string.

### 2. Install the rest of the bundle

```bash
kubectl apply -f operator/
```

This command applies the ServiceAccount, the Role, the RoleBinding, the
script ConfigMap, the controller Deployment and the `sample` Widget. The CRD
is reapplied with no effect (idempotent).

If you prefer to separate them:

```bash
kubectl apply -f operator/rbac.yaml
kubectl apply -f operator/script-configmap.yaml
kubectl apply -f operator/deployment.yaml
kubectl apply -f operator/widget-sample.yaml
```

### 3. Understand what was installed

- **CRD**: extends the Kubernetes API with the `Widget` kind. Without a controller, a
  Widget is just an object stored in etcd; nothing turns it into a
  ConfigMap.
- **ServiceAccount `widget-operator`**: identity of the controller Pod.
- **Role / RoleBinding**: authorize the controller to read the Widgets and to
  create/update the ConfigMaps in `cka-a09`. `get` on the ConfigMaps
  is necessary for `kubectl apply`, which reads the object before
  patching it.
- **ConfigMap `widget-operator-script`**: contains the
  reconciliation loop, mounted into the Pod under `/opt/operator/reconcile.sh`.
- **Deployment `widget-operator`**: runs `/bin/sh` on this script with
  the image `alpine/k8s:1.36.2`.
- **Widget `sample`**: the desired resource, with `spec.message: hello`.

The loop does the following every two seconds:

```text
list the Widgets of the namespace
for each one:
  read spec.message
  create/update the ConfigMap widget-<name> with data.message
```

This is the basic principle of an operator: a control loop that compares
the desired state (the Widgets) and the observed state (the ConfigMaps) then acts.

### 4. Verify the reconciliation

```bash
kubectl -n cka-a09 get pods -l app=widget-operator
kubectl -n cka-a09 logs deployment/widget-operator
kubectl -n cka-a09 get widgets.example.com
kubectl -n cka-a09 get configmap widget-sample -o yaml
```

The `widget-sample` ConfigMap must appear with:

```yaml
data:
  message: hello
```

## Verification

```bash
kubectl get crd widgets.example.com -o jsonpath='{.status.conditions[?(@.type=="Established")].status}'; echo
kubectl -n cka-a09 get deployment widget-operator
kubectl -n cka-a09 get widget.example.com sample -o yaml
kubectl -n cka-a09 get configmap widget-sample -o jsonpath='{.data.message}'; echo
```

Expected: `True`, `1/1`, a `sample` Widget with `message: hello`, and a
`widget-sample` ConfigMap with `message=hello`.

## Why this is realistic

- The CRD + CR + controller pattern is exactly that of real operators
  (Prometheus, cert-manager, database operators). The difference
  lies in the complexity of the controller, not in the principle.
- RBAC at the namespace level is the right scope: the controller needs
  neither Nodes nor Secrets, only the Widgets and the
  ConfigMaps of its namespace.
- The order CRD then CR is a classic mistake: a global `kubectl apply` on
  a bundle that contains both may fail as long as the CRD is not
  *Established*. In production, you often separate the CRD installation from
  that of the controller.
- The controller must be idempotent: it reapplies the ConfigMap on each
  pass and corrects a manual drift. This is the reconciliation logic that
  is expected of an operator.
