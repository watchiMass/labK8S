#!/usr/bin/env bash
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

value=$(kubectl get service mysql -o jsonpath='{.spec.clusterIP}' 2>/dev/null || true)
check_eq "Service mysql is headless (clusterIP None)" "$value" "None"

value=$(kubectl get statefulset mysql -o jsonpath='{.spec.replicas}' 2>/dev/null || true)
check_eq "StatefulSet mysql has 3 replicas" "$value" "3"

value=$(kubectl get statefulset mysql -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true)
check_eq "StatefulSet mysql has 3 ready replicas" "$value" "3"

for ordinal in 0 1 2; do
  check "Pod mysql-$ordinal is Ready" kubectl wait --for=condition=Ready "pod/mysql-$ordinal" --timeout=90s
  value=$(kubectl get pvc "data-mysql-$ordinal" -o jsonpath='{.status.phase}' 2>/dev/null || true)
  check_eq "PVC data-mysql-$ordinal is Bound" "$value" "Bound"
done

DNS_POD=cka-07-dns-check
if kubectl get pod mysql-0 >/dev/null 2>&1; then
  trap 'kubectl delete pod "$DNS_POD" --ignore-not-found=true >/dev/null 2>&1 || true' EXIT
  kubectl run "$DNS_POD" --image=busybox:1.37 --restart=Never --command -- \
    nslookup mysql-0.mysql.default.svc.cluster.local

  check "DNS check pod completes successfully" kubectl wait --for=jsonpath='{.status.phase}'=Succeeded "pod/$DNS_POD" --timeout=60s

  dns_output=$(kubectl logs "$DNS_POD" 2>/dev/null || true)
  check_contains "DNS resolves mysql-0.mysql.default.svc.cluster.local" "$dns_output" "mysql-0.mysql.default.svc.cluster.local"
else
  fail "DNS resolves mysql-0.mysql.default.svc.cluster.local" "Pod mysql-0 exists and is Ready before the DNS check" "Pod mysql-0 not found"
fi

summary
