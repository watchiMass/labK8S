#!/usr/bin/env bash
set -euo pipefail

kubectl get pod logger -n exercise-02 -o json | python3 -c '
import json, sys
p = json.load(sys.stdin)
assert p["status"]["phase"] == "Running", p["status"]["phase"]
ready = next((c for c in p["status"].get("conditions", []) if c["type"] == "Ready"), None)
assert ready and ready["status"] == "True", p["status"].get("conditions")
inits = p["spec"].get("initContainers", [])
assert len(inits) == 1, inits
sidecar = inits[0]
assert sidecar["name"] == "log-agent", sidecar
assert sidecar["image"] == "busybox:1.36", sidecar["image"]
assert sidecar.get("restartPolicy") == "Always", sidecar.get("restartPolicy")
cmd = sidecar.get("command") or sidecar.get("args") or []
cmd_text = " ".join(cmd)
assert "tail" in cmd_text and "-F" in cmd_text and "/var/log/app/app.log" in cmd_text, cmd
main = p["spec"]["containers"][0]
assert main["name"] == "app", main["name"]
assert any(m["name"] == "log-volume" and m["mountPath"] == "/var/log/app" for m in sidecar.get("volumeMounts", [])), sidecar.get("volumeMounts")
assert any(m["name"] == "log-volume" and m["mountPath"] == "/var/log/app" for m in main.get("volumeMounts", [])), main.get("volumeMounts")
assert any(v["name"] == "log-volume" and "emptyDir" in v for v in p["spec"].get("volumes", [])), p["spec"].get("volumes")
'
kubectl logs logger -n exercise-02 -c log-agent --tail=5 >/dev/null
echo "Native sidecar compliant: initContainer log-agent, restartPolicy Always, shared emptyDir."
