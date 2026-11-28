#!/usr/bin/env bash
set -euo pipefail

kubectl get service mysql -o json | python3 -c 'import json,sys; s=json.load(sys.stdin); assert s["spec"]["clusterIP"]=="None"'
kubectl get statefulset mysql -o json | python3 -c 'import json,sys; s=json.load(sys.stdin); assert s["spec"]["replicas"]==3 and s["status"].get("readyReplicas",0)==3'
for ordinal in 0 1 2; do
  kubectl wait --for=condition=Ready "pod/mysql-$ordinal" --timeout=90s
  kubectl get pvc "data-mysql-$ordinal" -o jsonpath='{.status.phase}' | grep -Fx Bound
done

DNS_POD=cka-07-dns-check
trap 'kubectl delete pod "$DNS_POD" --ignore-not-found=true >/dev/null 2>&1 || true' EXIT
kubectl run "$DNS_POD" --image=busybox:1.37 --restart=Never --command -- \
  nslookup mysql-0.mysql.default.svc.cluster.local
kubectl wait --for=jsonpath='{.status.phase}'=Succeeded "pod/$DNS_POD" --timeout=60s
kubectl logs "$DNS_POD" | grep -F 'mysql-0.mysql.default.svc.cluster.local'
