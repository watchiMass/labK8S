# Exercise 17 — kubectl debug: Pod and Node

**Environment: kubeadm-VMs · ~15 minutes**

> The node-debug part is interactive and checks a privileged Pod; the Pod-debug part is automated.

> Run this exercise on the control-plane node (`base`), from the desktop terminal.

## Lab Requirements

- Access to a node for Part B (node debugging).

## Tasks

### Part A: Debug a Pod

1. Create a namespace called `exercise-17`.
2. Create a Pod named `broken-app` with image `nginx:1.27`.
3. Attach a debug container to the running Pod using `kubectl debug`:
   - Image: `busybox:1.36`
   - Target the `broken-app` container so the process namespace is shared.
4. From inside the debug container, list the processes and confirm the nginx process is visible.
5. Inspect the filesystem and network from the debug container.
6. Exit the debug session.

### Part B: Debug a node

7. Run `kubectl debug` against a node to get a shell with host filesystem access.
8. Use `chroot /host` to access the node root.
9. Check the kubelet status from the debug session.
10. Exit the debug session.

## Verify

`validate.sh` checks Part A. Confirm Part B manually:

```bash
# Inside the node debug session
chroot /host
systemctl status kubelet
```

## Cleanup

```bash
bash reset.sh
```
