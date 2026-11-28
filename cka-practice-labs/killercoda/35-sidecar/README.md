# Sidecar

**Environment: both · ~12 minutes**

## Tasks

Update the existing `wordpress` Deployment:

1. Add a sidecar container named `sidecar` using image `busybox:stable`.
2. Set its command to `["/bin/sh", "-c", "tail -f /var/log/wordpress.log"]`.
3. Mount an `emptyDir` volume at `/var/log` in both the `wordpress` container and the `sidecar` container so they share `wordpress.log`.

## Cleanup

```bash
bash reset.sh
```
