# Exercise 03 — ConfigMap and Secret

**Environment: both · ~12 minutes**

## Tasks

1. Create a namespace called `exercise-03`.
2. Create a ConfigMap named `app-config` with:
   - `APP_MODE=production`
   - `LOG_LEVEL=debug`
3. Create a Secret named `db-creds` with:
   - `DB_USER=admin`
   - `DB_PASS=s3cretP@ss`
4. Create a Pod named `app` in `exercise-03` that:
   - Uses image `busybox:1.36` and command `sleep 3600`.
   - Loads `APP_MODE` and `LOG_LEVEL` from the ConfigMap as environment variables.
   - Loads `DB_USER` and `DB_PASS` from the Secret as environment variables.
   - Mounts the entire ConfigMap as files at `/etc/config/`.
5. Verify the environment variables are set inside the Pod.
6. Verify the mounted files exist at `/etc/config/`.

## Cleanup

```bash
bash reset.sh
```
