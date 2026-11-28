# Volume binding

**Level 3 · 15 minutes · 120 points · Environment: both**

Namespace `cka-t11` contains:

- PersistentVolume `data-pv` (1Gi, `ReadWriteOnce`, `storageClassName: manual`,
  reclaim policy `Retain`) backed by a `local` volume on the node recorded in
  `node.txt`;
- PersistentVolumeClaim `data` (namespace `cka-t11`);
- Deployment `writer` (1 replica, `busybox:1.36`), which mounts the claim at
  `/data` and runs:

  ```sh
  echo ready > /data/ready; sleep 3600
  ```

The Deployment `writer` stays `Pending`: its Pod never starts, and the claim is
not bound to the existing volume. The node recorded in `node.txt` already has
the local data directory prepared.

## Task

Make Deployment `writer` run against the existing PersistentVolume.

Requirements:

1. PersistentVolumeClaim `data` must be `Bound`.
2. Deployment `writer` must have 1 ready replica, `Running`.
3. The `writer` Pod must run on the node recorded in `node.txt`.
4. The file `/data/ready` inside the `writer` container must contain `ready`.
5. Do not create a new PersistentVolume, do not delete `data-pv`, and do not
   modify its capacity.
6. Keep the namespace `cka-t11` and the PersistentVolume's storage class,
   reclaim policy, local path and node affinity unchanged.
7. Only the Kubernetes documentation may be used.

## Prerequisites

- Kubernetes 1.14 or later (`local` PersistentVolume support).
- The data directory referenced by `data-pv` exists on the target node; it was
  created by `setup.sh`.
- The `busybox:1.36` image must be pullable.

## Workflow

```bash
bash setup.sh      # prepare the scenario
cat README.md      # solve the task here
bash validate.sh   # run until every check passes
bash reset.sh      # clean up (even if unsolved)
```
