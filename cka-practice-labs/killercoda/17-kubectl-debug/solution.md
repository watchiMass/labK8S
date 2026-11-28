# Solution — Debug a Pod and a Node with kubectl debug

## Root cause / approach

A minimal image does not contain diagnostic tools. `kubectl debug` attaches an **ephemeral container** to the Pod through the API (`spec.ephemeralContainers`); `--target=<container>` shares its process namespace, making the target's processes and network visible. For a node, `kubectl debug node/<node>` creates a privileged Pod `node-debugger-<node>` that mounts the host root at `/host`.

## Steps

```bash
kubectl create namespace exercise-17
kubectl run broken-app -n exercise-17 --image=nginx:1.27
kubectl wait -n exercise-17 --for=condition=Ready pod/broken-app --timeout=120s

# Part A: debug container sharing the target process namespace
kubectl debug -it broken-app -n exercise-17 \
  --image=busybox:1.36 --target=broken-app -- sh
# inside the session:
ps aux | grep nginx
ls -l /proc/1/root/etc/nginx
ip addr
exit

# Part B: node debug (manual)
NODE=$(kubectl get nodes -o jsonpath='{.items[0].metadata.name}')
kubectl debug node/"$NODE" -it --image=busybox:1.36
# inside the session:
chroot /host
systemctl status kubelet
exit
```

## Verification

```bash
bash validate.sh
```

Part B must be confirmed manually: inside the node debug session, run `chroot /host` and then `systemctl status kubelet`; the service should be active.

## Notes

- Part A is automated; Part B is interactive and must run on a node that allows privileged Pods.
- An ephemeral container cannot be removed: it disappears with the Pod. `reset.sh` deletes the `exercise-17` namespace and the `node-debugger-*` Pods.
