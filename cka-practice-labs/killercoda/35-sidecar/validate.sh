#!/usr/bin/env bash
set -euo pipefail

k() { kubectl "$@"; }

echo "Verifying the exercise criteria"

kubectl rollout status deployment/wordpress --timeout=120s
kubectl get deployment wordpress -o json | python3 -c 'import json,sys; d=json.load(sys.stdin)["spec"]["template"]["spec"]; cs={c["name"]:c for c in d["containers"]}; s=cs.get("sidecar"); w=cs.get("wordpress"); assert s and w and s["image"]=="busybox:stable" and s.get("command")==["/bin/sh","-c","tail -f /var/log/wordpress.log"]; shared={m["name"] for m in s.get("volumeMounts",[]) if m["mountPath"]=="/var/log"} & {m["name"] for m in w.get("volumeMounts",[]) if m["mountPath"]=="/var/log"}; assert shared and any(v["name"] in shared and "emptyDir" in v for v in d.get("volumes",[]))'
