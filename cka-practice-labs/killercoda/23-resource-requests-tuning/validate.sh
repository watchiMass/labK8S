#!/usr/bin/env bash
set -euo pipefail

kubectl get deployment -n exercise-23 -o json | python3 -c 'import json,sys; from decimal import Decimal; items=json.load(sys.stdin)["items"]; assert len(items)==1; d=items[0]; assert d["spec"]["replicas"]==3 and d.get("status",{}).get("availableReplicas",0)==3; r=d["spec"]["template"]["spec"]["containers"][0]["resources"]["requests"]; cpu=r["cpu"]; cpu_m=Decimal(cpu[:-1]) if cpu.endswith("m") else Decimal(cpu)*1000; mem=r["memory"]; factors={"Ki":1024,"Mi":1024**2,"Gi":1024**3}; unit=next((u for u in factors if mem.endswith(u)),None); mem_b=Decimal(mem[:-len(unit)])*factors[unit] if unit else Decimal(mem); assert 0<cpu_m<500 and 0<mem_b<512*1024**2'
kubectl get pods -n exercise-23 -o json | python3 -c 'import json,sys; ps=json.load(sys.stdin)["items"]; assert len(ps)==3 and all(p["status"]["phase"]=="Running" for p in ps)'
