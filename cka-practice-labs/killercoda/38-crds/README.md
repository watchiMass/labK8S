# CRDs

**Environment: both · ~12 minutes**

> Installs the cert-manager CRDs if they are missing.

`setup.sh` ensures the cert-manager CRDs are available. It does not install a cert-manager controller; this exercise inspects the API schema.

## Tasks

1. Create a list of all cert-manager CRDs and save it to `~/resources.yaml`.
2. Use `kubectl` to extract the documentation for the `subject` field of the Certificate custom resource and save it to `~/subject.yaml`. Any output format supported by `kubectl` is acceptable.

## Cleanup

```bash
bash reset.sh
```
