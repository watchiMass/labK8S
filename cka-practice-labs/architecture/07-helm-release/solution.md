# Solution — Helm release lifecycle

> Read this after attempting the exercise.

## Symptom

The local chart `chart/` exists, the namespace `cka-a07` exists, but no
release `storefront` is installed. The objective is to build a Helm
history of three revisions ending on the state of revision 1.

## Diagnosis

```bash
helm -n cka-a07 list
helm -n cka-a07 status storefront
helm -n cka-a07 history storefront
kubectl -n cka-a07 get deployment,service,pods
```

As long as no release is installed, `helm status` returns
`Error: release: not found`. We also check the chart rendering before
installing it:

```bash
helm template storefront ./chart
```

The rendering must produce a Deployment with `replicas: 1`, the image
`nginx:1.27-alpine` and a Service on port 80.

## Fix

### 1. Install the release with 2 replicas (revision 1)

```bash
helm install storefront ./chart -n cka-a07 --set replicaCount=2
```

`--set replicaCount=2` overrides the value `1` from `values.yaml` for this
release. The chart is not modified: the value remains parameterizable.

### 2. Verify revision 1

```bash
helm status storefront -n cka-a07
helm get values storefront -n cka-a07
kubectl -n cka-a07 rollout status deployment/storefront
```

### 3. Move to 3 replicas (revision 2)

```bash
helm upgrade storefront ./chart -n cka-a07 --set replicaCount=3
helm history storefront -n cka-a07
```

`helm upgrade` creates a new revision. By default, values that are not
specified start again from the chart's `values.yaml`; here `replicaCount=3` is
explicitly provided.

### 4. Return to revision 1 (revision 3)

```bash
helm rollback storefront 1 -n cka-a07
helm history storefront -n cka-a07
```

The rollback does not "delete" revision 2: it creates a **new**
revision 3 whose content (manifests and values) is that of revision 1.
That is why the current revision is 3 and `replicaCount` goes back
to 2.

### 5. Verify the final state

```bash
helm status storefront -n cka-a07        # STATUS: deployed, REVISION: 3
helm get values storefront -n cka-a07    # replicaCount: 2
kubectl -n cka-a07 get deployment storefront
kubectl -n cka-a07 get pods -l app.kubernetes.io/instance=storefront
```

## Verification

The validator checks:

- `helm status`: `STATUS: deployed` and `REVISION: 3`;
- `helm history`: at least three revision lines;
- `helm get values`: `replicaCount: 2`;
- Deployment `storefront`: 2 requested replicas, 2 ready, image
  `nginx:1.27-alpine`.

```bash
bash validate.sh
```

## Why this is realistic

- Helm keeps each revision in Secrets of the namespace
  (`sh.helm.release.v1.storefront.vN`). This is what allows an instant
  rollback without rebuilding the manifests by hand.
- A rollback is not a destructive "undo": it adds a revision, which
  leaves an auditable trace of the operation.
- Understanding the precedence of values (`--set` > `-f` > `values.yaml`) avoids
  surprises during upgrades. `helm get values` only shows the values
  supplied by the user, not all the default values of the chart.
- Modifying the templates to write `replicas: 2` there "would work"
  once, but would break the parameterizability of the chart and the spirit of the
  exercise.
