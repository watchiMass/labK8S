# TLS Configuration

**Environment: kubeadm-VMs · ~15 minutes**

> Edits /etc/hosts on the control-plane node; reset restores it. Requires sudo.

> Run this exercise on the control-plane node (`base`), from the desktop terminal.

An existing Deployment runs in the `nginx-static` namespace with a ConfigMap that allows TLS 1.2 and TLS 1.3, and a TLS Secret. The Service `nginx-service` exposes the Deployment.

## Tasks

1. Configure the `nginx-config` ConfigMap to allow only TLS 1.3.
2. Add the Service IP address to `/etc/hosts` as `ckaquestion.k8s.local`.
3. Restart the `nginx-static` Deployment so NGINX reloads the ConfigMap.
4. Verify the result.

## Verify

```bash
curl -vk --tls-max 1.2 https://ckaquestion.k8s.local   # must fail
curl -vk --tlsv1.3 https://ckaquestion.k8s.local       # must work
```

## Cleanup

```bash
bash reset.sh
```
