# TLS and isolation

**Level 3 · 15 minutes · 120 points · Environment: both**

Namespace `cka-n11` contains:

- Deployment `web` (1 replica, `hashicorp/http-echo`, `-text=web`) and Service
  `web` (`ClusterIP`, port 80 → container port 5678);
- Pod `client` (`busybox`), used to test connectivity.

The ingress-nginx controller is installed. Two self-signed files are available
in this directory: `tls.crt` and `tls.key`. They were generated for the
hostname `secure.example.com`. The HTTPS NodePort of the ingress-nginx
controller is stored in `https-nodeport.txt` and a node IP in `nodeip.txt`.

`client` can currently reach `web` directly through its Service.

## Task

1. Create a TLS Secret named `web-tls` in namespace `cka-n11` from the
   provided `tls.crt` and `tls.key` files.
2. Create an Ingress named `web-tls` in namespace `cka-n11`, using ingress
   class `nginx`, that:
   - serves the host `secure.example.com`;
   - terminates TLS with the `web-tls` Secret;
   - sends path `/` (type `Prefix`) to Service `web` on port 80.
3. Create a NetworkPolicy named `web-ingress` in namespace `cka-n11` so that
   only Pods running in the `ingress-nginx` namespace can reach the `web` Pods
   on their container port. Direct access from Pod `client` to the `web`
   Service must be blocked, while HTTPS traffic through the controller must
   still return `web`.

Do not modify the `web` Deployment, its Service or Pod `client`.
Do not delete or reinstall the ingress-nginx controller.

Only the Kubernetes documentation may be used.

## Prerequisites

- Kubernetes 1.25 or later.
- ingress-nginx installed and Available (it is prepared by `setup.sh`).
- A CNI plugin that enforces NetworkPolicy (Calico, Cilium, Antrea, ...).
- `openssl`, `curl` and the image `hashicorp/http-echo:1.0` must be available.

## Workflow

```bash
bash setup.sh      # prepare the scenario
cat README.md      # solve the task here
bash validate.sh   # run until every check passes
bash reset.sh      # clean up (even if unsolved)
```
