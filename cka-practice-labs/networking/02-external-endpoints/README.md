# External endpoints

**Level 1 · 6 minutes · 50 points · Environment: both**

Two namespaces are prepared:

- `cka-n02-ext` runs a Deployment `mock-external` (1 replica,
  `nginx:1.27-alpine`) that simulates a service living outside Kubernetes. The
  IP of its running Pod is recorded in `target-ip.txt` in this directory.
- `cka-n02` contains a Pod `client` (`curlimages/curl:8.10.1`) used to test
  connectivity.

No Service exists in `cka-n02`.

## Task

Expose the external workload through a Kubernetes Service in `cka-n02`:

1. Create a Service `external-api` of type `ClusterIP`, listening on port 80.
2. The Service must have **no selector**.
3. Create an EndpointSlice that backs `external-api`, labelled
   `kubernetes.io/service-name=external-api`.
4. The EndpointSlice must contain exactly the Pod IP written in
   `target-ip.txt`, on TCP port 80, with the endpoint marked ready.
5. From Pod `client`, this command must return the nginx welcome page:

   ```bash
   curl -fsS http://external-api.cka-n02.svc.cluster.local/
   ```

6. Do not modify the `mock-external` Deployment or the `client` Pod.

Only the Kubernetes documentation may be used.

## Prerequisites

- Kubernetes 1.27 or later (`discovery.k8s.io/v1` EndpointSlice API).
- A CNI plugin. No NetworkPolicy is involved.
- Images `nginx:1.27-alpine` and `curlimages/curl:8.10.1` must be pullable.

## Workflow

```bash
bash setup.sh      # prepare the scenario
cat README.md      # solve the task here
bash validate.sh   # run until every check passes
bash reset.sh      # clean up (even if unsolved)
```
