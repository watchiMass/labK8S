# Exercise 10 — Static Pod

**Environment: kubeadm-VMs · ~10 minutes**

> Adds a manifest to the control-plane staticPodPath; reset removes it.

> Run this exercise on the control-plane node (`base`), from the desktop terminal.

## Tasks

1. Find the static Pod manifest directory configured for the kubelet.
2. Create a manifest named `static-web.yaml` for a Pod named `static-web` with:
   - Image: `nginx:1.27`
   - Container port: 80
3. Verify the Pod appears in `k get pods`; its name is `static-web-<node>`.
4. Try to delete the Pod with `kubectl` and observe what happens.
5. Delete the manifest file and verify the Pod disappears.
6. Recreate the manifest and verify the Pod returns.

## Cleanup

```bash
bash reset.sh
```
