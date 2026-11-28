# Taints and Tolerations

**Environment: kubeadm-VMs · ~10 minutes**

> Adds a taint to node01; reset removes it.

> Run this exercise on the control-plane node (`base`), from the desktop terminal.

## Tasks

1. Add a taint to `node01` so that normal Pods cannot be scheduled there: key `PERMISSION`, value `granted`, effect `NoSchedule`.
2. Create a Pod named `node01-pod` with:
   - Label `exercise=cka-prep-42`
   - Image `busybox:1.36`
   - Command `sleep 3600`
   - A toleration matching the taint
   - `nodeName: node01`

## Cleanup

```bash
bash reset.sh
```
