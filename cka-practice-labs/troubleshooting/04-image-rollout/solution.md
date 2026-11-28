# Solution — Catalog rollout blocked

> Read this after attempting the exercise.

## Symptom

The `catalog` Deployment (`cka-t04` namespace, 2 replicas) does not finish its
rollout: `kubectl get deployment` shows `0/2`, and no Pod becomes
available. The Pods exist but the containers never start.

## Diagnosis

### 1. Deployment and Pod status

```bash
kubectl -n cka-t04 get deployment catalog
kubectl -n cka-t04 get pods -o wide
kubectl -n cka-t04 get rs
```

The Pods are in `ErrImagePull` or `ImagePullBackOff`. The Deployment remains at
`0/2` ready replicas and its `rollout status` does not progress.

### 2. Read the Pod events

```bash
kubectl -n cka-t04 describe pod -l app=catalog
```

The `Events` section is the most direct source:

```text
Warning  Failed      Failed to pull image "nginx:1.27.9-alpine": ...
  manifest unknown / not found
Warning  Failed      Error: ErrImagePull
Warning  BackOff     Back-off pulling image "nginx:1.27.9-alpine"
```

`manifest unknown` (or `not found`) means that **the requested tag does not exist
in the registry**. It is neither an authentication problem
(`ImagePullSecret`), nor a network problem: the registry responds but does not know
this tag.

### 3. Confirm the requested image

```bash
kubectl -n cka-t04 get deployment catalog \
  -o jsonpath='{.spec.template.spec.containers[*].image}'; echo
```

The Deployment references `nginx:1.27.9-alpine`, whereas the approved image is
`nginx:1.27-alpine`. The tag `1.27.9-alpine` was never published.

### 4. Why the rollout is blocked

The image is part of the Pod's `spec.template`. Kubernetes cannot start
a container whose image cannot be found, so no Pod of the new
ReplicaSet becomes ready. The Deployment cannot reach the number of
available replicas and the rollout waits indefinitely (it does not
"fail" with an error code: it waits).

## Fix

Update the image of the `catalog` container to the approved tag:

```bash
kubectl -n cka-t04 set image deployment/catalog catalog=nginx:1.27-alpine
```

This command modifies `spec.template`, creates a new ReplicaSet and
triggers a `RollingUpdate` rollout. The old failing Pods are
progressively replaced by Pods able to pull the image.

Equivalent with edit or patch:

```bash
kubectl -n cka-t04 edit deployment catalog
# or
kubectl -n cka-t04 patch deployment catalog --type=merge -p '
spec:
  template:
    spec:
      containers:
        - name: catalog
          image: nginx:1.27-alpine
'
```

The merge patch above must keep the container name (`catalog`) to
target the right element; interactive editing is often safer for a
list of containers.

Follow the rollout:

```bash
kubectl -n cka-t04 rollout status deployment/catalog
```

The number of replicas (2) must not be modified and a second Deployment
must not be created: the fix applies to the existing template.

## Verification

```bash
kubectl -n cka-t04 get deployment catalog
kubectl -n cka-t04 get pods -o wide
kubectl -n cka-t04 describe pod -l app=catalog | tail -n 25
bash validate.sh
```

Expected result:

- `catalog` Deployment: `2/2` ready replicas, image
  `nginx:1.27-alpine`;
- two Pods `Running` and `Ready`, none in `ImagePullBackOff` or
  `ErrImagePull`;
- `kubectl rollout status deployment/catalog` completes successfully;
- the events no longer show an image pull failure.

## Why this is realistic

- A wrong tag (typo, non-existent version, tag removed from
  the registry) is one of the most frequent causes of a blocked rollout.
- The Pod stays alive in `ImagePullBackOff` instead of failing outright:
  without reading the events, one might believe it is a scheduling or
  resource problem.
- `kubectl describe pod` and `kubectl rollout status` are the exam
  reflexes: the events name the image and the exact reason
  (`manifest unknown`), which avoids looking in the wrong place.
- The fix with `kubectl set image` is atomic, traceable and changes neither
  the number of replicas nor the identity of the Deployment.
