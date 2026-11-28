# Resource Allocation

**Environment: both · ~12 minutes**

## Tasks

1. Scale the `wordpress-resources` Deployment to 0 replicas.
2. Edit the Deployment and divide the node's resources evenly across its 3 Pods.
3. Assign equal CPU and memory requests and limits to each Pod, with enough overhead to keep the node stable.
4. Ensure the init container and the main container use exactly the same requests and limits.
5. Scale the Deployment back to 3 replicas.

## Cleanup

```bash
bash reset.sh
```
