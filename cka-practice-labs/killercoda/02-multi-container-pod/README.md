# Exercise 02 — Multi-Container Pod (Native Sidecar)

**Environment: both · ~12 minutes**

Create a Pod with a native sidecar that tails the main container's log file.

## Tasks

1. Create a namespace called `exercise-02`.
2. Create a Pod named `logger` in `exercise-02` with:
   - An init container `log-agent` using `busybox:1.36`, with `restartPolicy: Always`, running `tail -F /var/log/app/app.log`, and mounting the shared volume at `/var/log/app`.
   - A main container `app` using `busybox:1.36` that appends a line to `/var/log/app/app.log` every 3 seconds and mounts the shared volume at `/var/log/app`.
   - An `emptyDir` volume named `log-volume`.
3. Verify both containers are running.
4. Check the `log-agent` logs to see the streamed output.

## Cleanup

```bash
bash reset.sh
```
