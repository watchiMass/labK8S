# Solution — Orders API restart loop

> Read this after attempting the exercise.

## Symptom

The Pod of the `orders-api` Deployment (`cka-t03` namespace) restarts in a loop:
`kubectl get pods` shows increasing restart counts and the
`CrashLoopBackOff` state. The Deployment has no ready replica, even though the Pod is
properly scheduled and the `busybox:1.36` image is available.

## Diagnosis

### 1. Read the container logs

```bash
kubectl -n cka-t03 get pods
kubectl -n cka-t03 logs deployment/orders-api
kubectl -n cka-t03 logs deployment/orders-api --previous
```

The output immediately shows:

```text
ERROR: /etc/orders/app.conf is missing
```

The script starts, does not find the expected file, prints the error and exits
with code 1. Since `restartPolicy` is `Always` (the default value for a
Deployment Pod), the kubelet restarts the container, which fails again: the
backoff delay increases progressively up to `CrashLoopBackOff`.

### 2. Understand the volume mount

```bash
kubectl -n cka-t03 describe deployment orders-api
kubectl -n cka-t03 get pod -l app=orders-api \
  -o jsonpath='{.items[0].spec.containers[0].volumeMounts}'; echo
kubectl -n cka-t03 get configmap orders-config -o yaml
```

We see:

- the `orders-config` ConfigMap is mounted **as a whole** on `/etc/orders`;
- the command tests `/etc/orders/app.conf`;
- the ConfigMap contains only one key: `application.conf`.

When a ConfigMap is mounted as a volume, **each key becomes a file of the
same name** in the mount directory. Here the file actually created is
`/etc/orders/application.conf`. The file `/etc/orders/app.conf` therefore does not
exist, hence the failure of `test -f`.

The ConfigMap content is correct (`application.conf: mode=production`) and
the task forbids modifying it. The problem is in the Deployment: the expected
name (`app.conf`) does not match the key (`application.conf`).

## Fix

Two valid fixes, to be applied to the Deployment only.

### Option A — adapt the command to the real file name

```bash
kubectl -n cka-t03 edit deployment orders-api
```

Replace `app.conf` with `application.conf` in the command:

```yaml
          command:
            - sh
            - -c
            - |
              test -f /etc/orders/application.conf || { echo "ERROR: /etc/orders/application.conf is missing"; exit 1; }
              echo "orders-api started"
              exec sleep 3600
```

### Option B — project the key under the expected name

Keep the original command and add an `items` entry to the volume, which
renames the `application.conf` key to the file `app.conf`:

```yaml
      volumes:
        - name: config
          configMap:
            name: orders-config
            items:
              - key: application.conf
                path: app.conf
```

The mount stays on `/etc/orders`, and `/etc/orders/app.conf` then exists.
Note: as soon as `items` is used, only the listed keys are projected;
this is harmless here because the ConfigMap has only one key.

Any modification of `spec.template` triggers a new ReplicaSet and an
automatic rollout; the old failing Pod is replaced.

## Verification

```bash
kubectl -n cka-t03 rollout status deployment/orders-api
kubectl -n cka-t03 get pods
kubectl -n cka-t03 logs deployment/orders-api
bash validate.sh
```

Expected result:

- the Deployment shows `1/1` ready replica;
- the Pod is `Running` and `Ready`;
- the logs contain `orders-api started`;
- no Pod is in `CrashLoopBackOff`;
- the `orders-config` ConfigMap has not changed
  (`application.conf` = `mode=production`).

## Why this is realistic

- Mounting a ConfigMap/Secret as a volume projects keys as
  files: renaming a key or expecting a different file name is a
  very common mistake during a configuration migration.
- The application code fails at startup with an explicit message, but the
  symptom visible from Kubernetes (`CrashLoopBackOff`) says nothing about the file
  name: you have to read the logs.
- The two fixes illustrate two common approaches: adapt the
  consumer, or adapt the projection via `items` without touching the
  ConfigMap — which is often required when the configuration is shared
  between several applications.
