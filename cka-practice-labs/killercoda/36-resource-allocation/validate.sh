#!/usr/bin/env bash
# Validates the "Resource Allocation" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

DEPLOY=wordpress-resources

check "Deployment wordpress-resources rolls out successfully" \
  kubectl rollout status deployment/"$DEPLOY" --timeout=180s

replicas=$(kubectl get deployment "$DEPLOY" -o jsonpath='{.spec.replicas}' 2>/dev/null || true)
check_eq "Deployment wordpress-resources has 3 replicas" "$replicas" "3"

available=$(kubectl get deployment "$DEPLOY" -o jsonpath='{.status.availableReplicas}' 2>/dev/null || true)
check "At least 3 replicas are available" bash -c '[[ "${1:-0}" -ge 3 ]]' _ "$available"

deployment_json() {
  kubectl get deployment "$DEPLOY" -o json 2>/dev/null
}

resources_defined() {
  deployment_json | python3 -c '
import json, sys
d = json.load(sys.stdin)
spec = d["spec"]["template"]["spec"]
containers = spec.get("initContainers", []) + spec["containers"]
assert containers, "no containers"
for container in containers:
    resources = container.get("resources", {})
    assert "requests" in resources and "limits" in resources, resources
'
}

requests_nonzero() {
  deployment_json | python3 -c '
import json, sys

def cpu_m(value):
    return float(value[:-1]) if value.endswith("m") else float(value) * 1000

def mem_b(value):
    units = {"Ki": 1024, "Mi": 1024 ** 2, "Gi": 1024 ** 3, "K": 1000, "M": 1000 ** 2, "G": 1000 ** 3}
    for unit, factor in units.items():
        if value.endswith(unit):
            return float(value[:-len(unit)]) * factor
    return float(value)

d = json.load(sys.stdin)
spec = d["spec"]["template"]["spec"]
containers = spec.get("initContainers", []) + spec["containers"]
assert containers, "no containers"
for container in containers:
    resources = container.get("resources", {})
    assert cpu_m(resources["requests"]["cpu"]) > 0, resources
    assert mem_b(resources["requests"]["memory"]) > 0, resources
'
}

requests_identical() {
  deployment_json | python3 -c '
import json, sys
d = json.load(sys.stdin)
spec = d["spec"]["template"]["spec"]
containers = spec.get("initContainers", []) + spec["containers"]
assert containers, "no containers"
first = containers[0]["resources"]["requests"]
for container in containers:
    assert container["resources"]["requests"] == first, container["resources"]["requests"]
'
}

limits_identical() {
  deployment_json | python3 -c '
import json, sys
d = json.load(sys.stdin)
spec = d["spec"]["template"]["spec"]
containers = spec.get("initContainers", []) + spec["containers"]
assert containers, "no containers"
first = containers[0]["resources"]["limits"]
for container in containers:
    assert container["resources"]["limits"] == first, container["resources"]["limits"]
'
}

check "Every container defines resource requests and limits" resources_defined
check "Every container requests a non-zero CPU and memory quantity" requests_nonzero
check "Resource requests are identical across all containers" requests_identical
check "Resource limits are identical across all containers" limits_identical

summary
