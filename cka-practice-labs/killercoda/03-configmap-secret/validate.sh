#!/usr/bin/env bash
set -euo pipefail

kubectl get configmap app-config -n exercise-03 -o json | python3 -c '
import json, sys
d = json.load(sys.stdin)["data"]
assert d.get("APP_MODE") == "production", d
assert d.get("LOG_LEVEL") == "debug", d
'

kubectl get secret db-creds -n exercise-03 -o json | python3 -c '
import base64, json, sys
d = json.load(sys.stdin)["data"]
assert base64.b64decode(d["DB_USER"]).decode() == "admin", d
assert base64.b64decode(d["DB_PASS"]).decode() == "s3cretP@ss", d
'

[[ "$(kubectl exec app -n exercise-03 -- printenv APP_MODE)" == production ]] || { echo "APP_MODE incorrect" >&2; exit 1; }
[[ "$(kubectl exec app -n exercise-03 -- printenv LOG_LEVEL)" == debug ]] || { echo "LOG_LEVEL incorrect" >&2; exit 1; }
[[ "$(kubectl exec app -n exercise-03 -- printenv DB_USER)" == admin ]] || { echo "DB_USER incorrect" >&2; exit 1; }
[[ "$(kubectl exec app -n exercise-03 -- printenv DB_PASS)" == 's3cretP@ss' ]] || { echo "DB_PASS incorrect" >&2; exit 1; }

[[ "$(kubectl exec app -n exercise-03 -- cat /etc/config/APP_MODE)" == production ]] || { echo "file APP_MODE incorrect" >&2; exit 1; }
[[ "$(kubectl exec app -n exercise-03 -- cat /etc/config/LOG_LEVEL)" == debug ]] || { echo "file LOG_LEVEL incorrect" >&2; exit 1; }

echo "ConfigMap, Secret, environment variables and mounted files compliant."
