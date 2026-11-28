# Solution — Production Kustomize overlay

> Read this after attempting the exercise.

## Symptom

The base is functional but generic: it deploys `web`, 1 replica, with
the image `nginx:1.25-alpine`. The overlay `overlays/prod/kustomization.yaml` only
contains the namespace and the reference to the base. A `kubectl kustomize
overlays/prod` therefore produces no customization.

## Diagnosis

```bash
kubectl kustomize overlays/prod
kubectl apply -k overlays/prod --dry-run=client -o yaml
```

The rendering still shows:

- objects named `web`;
- `replicas: 1`;
- the image `nginx:1.25-alpine`;
- no `tier=frontend` label.

The base must not be modified: all differences must come from
the overlay.

## Fix

Complete `overlays/prod/kustomization.yaml`:

```yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
namespace: cka-a08

resources:
  - ../../base

namePrefix: prod-

labels:
  - pairs:
      tier: frontend
    includeSelectors: true

images:
  - name: nginx
    newTag: 1.27-alpine

replicas:
  - name: web
    count: 3
```

Then apply:

```bash
kubectl apply -k overlays/prod
```

### Explanation of each field

- `namePrefix: prod-` renames all the objects of the base and updates the
  internal references. The Deployment and the Service become `prod-web`.
- `labels` with `includeSelectors: true` adds `tier=frontend` to the metadata
  and to the selectors. The Pods created by the Deployment therefore carry the label, and
  the Services keep selecting the right Pods. The old syntax
  `commonLabels` does the same thing but is deprecated.
- `images` replaces only the tag of the `nginx` image; it does not touch
  the base on disk.
- `replicas` targets the name of the Deployment **in the base** (`web`), even after
  the prefix is applied. Kustomize resolves this name via the original identity of
  the resource.
- `namespace` places all namespaced objects in `cka-a08`.

### Preview before applying

```bash
kubectl kustomize overlays/prod
kubectl diff -k overlays/prod
```

`kubectl kustomize` does not contact the API: it prints the final YAML.
`kubectl apply -k` renders then applies. That is why you must not
edit the live objects by hand: the next `apply -k` would overwrite these
changes.

## Verification

```bash
kubectl -n cka-a08 get deployment,service,pods -o wide
kubectl -n cka-a08 get deployment prod-web \
  -o jsonpath='{.spec.replicas}{" "}{.spec.template.spec.containers[0].image}{"\n"}'
kubectl -n cka-a08 get pods -l tier=frontend
kubectl -n cka-a08 get service prod-web -o jsonpath='{.metadata.labels.tier}{"\n"}'
grep -n 'image:\|replicas:' base/deployment.yaml
```

Expected:

- `prod-web`: 3/3 ready, image `nginx:1.27-alpine`;
- three Pods with the label `tier=frontend`;
- Service `prod-web` with `tier=frontend`;
- the base still shows `nginx:1.25-alpine` and `replicas: 1`.

## Why this is realistic

- Kustomize separates a reusable base (common to all environments)
  from per-environment overlays. Modifying the base for a prod need
  would contaminate dev and staging.
- `namePrefix` lets several environments coexist in the same
  cluster or makes the names explicit.
- `labels` with `includeSelectors` is the classic trap: adding a label
  only to the metadata does not change the selector, and the Service may no
  longer route to the Pods if the selector becomes inconsistent.
- `kubectl kustomize`/`kubectl diff -k` are the review tools before
  applying, exactly like a `terraform plan`.
