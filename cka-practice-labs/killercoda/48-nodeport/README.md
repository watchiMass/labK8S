# NodePort

**Environment: both · ~10 minutes**

The `nodeport-deployment` Deployment runs in the `relative` namespace.

## Tasks

1. Configure the Deployment to expose container port `80` with the name `http` and protocol `TCP`.
2. Create a Service named `nodeport-service` in `relative` with:
   - Type: `NodePort`
   - Port `80`, target port `80`, protocol `TCP`
   - Node port `30080`

## Cleanup

```bash
bash reset.sh
```
