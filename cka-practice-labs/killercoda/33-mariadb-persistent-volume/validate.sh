#!/usr/bin/env bash
set -euo pipefail

kubectl get pvc mariadb -n mariadb -o json | python3 -c '
import json, sys
p = json.load(sys.stdin)
assert p["spec"]["accessModes"] == ["ReadWriteOnce"], p["spec"]["accessModes"]
assert p["spec"]["resources"]["requests"]["storage"] == "250Mi", p["spec"]["resources"]["requests"]
assert p["status"]["phase"] == "Bound", p["status"]
'

kubectl rollout status deployment/mariadb -n mariadb --timeout=120s
kubectl get deployment mariadb -n mariadb -o json | python3 -c '
import json, sys
d = json.load(sys.stdin)
volumes = {v["name"]: v for v in d["spec"]["template"]["spec"]["volumes"]}
claim = volumes.get("mariadb-storage", {}).get("persistentVolumeClaim", {}).get("claimName")
assert claim == "mariadb", claim
'
echo "PVC mariadb (250Mi, RWO) Bound and Deployment linked to the correct claim."
