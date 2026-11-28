# Solution — Add a sidecar to the WordPress Deployment

## Root cause / approach

The `wordpress` Deployment already has an `emptyDir` volume named
`wordpress-logs`, mounted in the `wordpress` container at `/var/log`. A second
container in the same Pod can mount the same volume, so both containers share
`wordpress.log`. Adding the `sidecar` container that follows this file with
`tail -f` is enough.

## Steps

```bash
# Add the sidecar container that mounts the existing emptyDir volume
kubectl patch deployment wordpress --type=json -p '[{
  "op": "add",
  "path": "/spec/template/spec/containers/-",
  "value": {
    "name": "sidecar",
    "image": "busybox:stable",
    "command": ["/bin/sh", "-c", "tail -f /var/log/wordpress.log"],
    "volumeMounts": [
      {"name": "wordpress-logs", "mountPath": "/var/log"}
    ]
  }
}]'

# Wait for the new Pod
kubectl rollout status deployment/wordpress --timeout=120s
```

## Verification

```bash
bash validate.sh
```

## Notes

- The `wordpress-logs` volume (`emptyDir`) already exists in the Pod; do not
  create a second one, reuse the same name in the sidecar.
- `emptyDir` is shared by the containers of the Pod and disappears with it:
  the logs are not persistent.
- You can also use `kubectl edit deployment wordpress` and add the container
  under `spec.template.spec.containers`.
