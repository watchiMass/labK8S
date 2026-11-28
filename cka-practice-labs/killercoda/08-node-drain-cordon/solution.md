# Solution — Node Drain and Cordon

## Root cause / approach

`cordon` marks a node `SchedulingDisabled` without evicting existing Pods. `drain` cordons then evicts Pods (except DaemonSets, and Pods with local data when the matching flag is used). `uncordon` makes the node schedulable again.

## Steps

```bash
# On the control-plane (base)
NODE=$(sed -n '1p' "$HOME/.cka-labs/cka-08-node-state")
kubectl get nodes

kubectl cordon "$NODE"
kubectl get node "$NODE"          # STATUS ... SchedulingDisabled

kubectl create deployment drain-test -n default --image=nginx:1.27 --replicas=3
kubectl get pods -n default -o wide

kubectl drain "$NODE" --ignore-daemonsets --delete-emptydir-data
kubectl get pods -n default -o wide --field-selector spec.nodeName="$NODE"

kubectl uncordon "$NODE"
kubectl scale deployment drain-test -n default --replicas=6
kubectl rollout status deployment/drain-test -n default
```

## Verification

```bash
kubectl get nodes
kubectl get pods -n default -o wide
bash validate.sh
```

## Notes

- Run from the control-plane (`base`): `setup.sh` records the selected worker in `~/.cka-labs/cka-08-node-state`.
- `--ignore-daemonsets` allows eviction despite DaemonSets; `--delete-emptydir-data` accepts losing `emptyDir` volumes.
- `reset.sh` restores the saved cordon state (uncordon if the node was not cordoned) and deletes the `drain-test` Deployment.
- The Deployment must end with 6 available replicas and the node uncordoned.
