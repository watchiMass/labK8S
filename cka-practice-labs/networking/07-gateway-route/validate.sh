#!/usr/bin/env bash
# Validates the "Gateway route" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-n07

info "Validating Gateway edge, HTTPRoute split and their spec..."

# --- Gateway ----------------------------------------------------------------
gw_class=$(kubectl -n "$NS" get gateway edge \
  -o jsonpath='{.spec.gatewayClassName}' 2>/dev/null || true)
check_eq "Gateway edge exists and uses gatewayClassName example" "$gw_class" "example"

gw_listeners=$(kubectl -n "$NS" get gateway edge \
  -o jsonpath='{range .spec.listeners[*]}{.name}{":"}{.port}{" "}{end}' 2>/dev/null || true)
check_contains "Gateway edge has an HTTP listener named http on port 80" \
  "$gw_listeners" "http:80"

# --- HTTPRoute identity and attachment -------------------------------------
route_name=$(kubectl -n "$NS" get httproute split \
  -o jsonpath='{.metadata.name}' 2>/dev/null || true)
check_eq "HTTPRoute split exists in $NS" "$route_name" "split"

parent_refs=$(kubectl -n "$NS" get httproute split \
  -o jsonpath='{range .spec.parentRefs[*]}{.name}{":"}{.sectionName}{" "}{end}' 2>/dev/null || true)
check_contains "HTTPRoute split attaches to Gateway edge, listener http" \
  "$parent_refs" "edge:http"

hostnames=$(kubectl -n "$NS" get httproute split \
  -o jsonpath='{.spec.hostnames[*]}' 2>/dev/null || true)
check_contains "HTTPRoute split matches hostname app.example.com" \
  "$hostnames" "app.example.com"

# --- Rules: one line per rule, "path|name:port:weight,..." ------------------
rule_dump=$(kubectl -n "$NS" get httproute split \
  -o jsonpath='{range .spec.rules[*]}{.matches[0].path.value}{"|"}{range .backendRefs[*]}{.name}{":"}{.port}{":"}{.weight}{","}{end}{"\n"}{end}' 2>/dev/null || true)

check_contains "HTTPRoute split has a /canary path rule" "$rule_dump" "/canary|"
check_contains "HTTPRoute split has a / path rule" "$rule_dump" "/|"

canary_line=$(printf '%s\n' "$rule_dump" | awk -F'|' '$1 == "/canary" {print $2; exit}')
root_line=$(printf '%s\n' "$rule_dump" | awk -F'|' '$1 == "/" {print $2; exit}')

canary_count=$(printf '%s' "$canary_line" | tr ',' '\n' | sed '/^$/d' | wc -l | tr -d ' ')
check_eq "Rule /canary has exactly one backendRef" "$canary_count" "1"
check_contains "Rule /canary targets Service canary on port 80" \
  "$canary_line" "canary:80:"

canary_weight=$(printf '%s' "$canary_line" | tr ',' '\n' | sed '/^$/d' \
  | awk -F: '{print $3; exit}')
if [[ -z "$canary_weight" ]]; then
  # An omitted weight defaults to 1, i.e. 100% of the traffic.
  canary_weight="1"
fi
if [[ -z "$canary_line" ]]; then
  fail "Rule /canary sends 100% of the traffic to canary" "a /canary rule with a canary backend" "no /canary rule found"
elif [[ "$canary_weight" == "100" || "$canary_weight" == "1" ]]; then
  pass "Rule /canary sends 100% of the traffic to canary"
else
  fail "Rule /canary sends 100% of the traffic to canary" "weight 100 (or default 1)" "weight $canary_weight"
fi

root_count=$(printf '%s' "$root_line" | tr ',' '\n' | sed '/^$/d' | wc -l | tr -d ' ')
check_eq "Rule / has exactly two backendRefs" "$root_count" "2"
check_contains "Rule / sends 90% to Service stable on port 80" "$root_line" "stable:80:90"
check_contains "Rule / sends 10% to Service canary on port 80" "$root_line" "canary:80:10"

# --- Path match types -------------------------------------------------------
if [[ -z "$rule_dump" ]]; then
  fail "All path matches use PathPrefix (or the default)" "HTTPRoute split with rules using PathPrefix or the default" "no rules found"
else
  path_types=$(kubectl -n "$NS" get httproute split \
    -o jsonpath='{range .spec.rules[*]}{.matches[0].path.type}{"\n"}{end}' 2>/dev/null || true)
  bad_types=$(printf '%s\n' "$path_types" | sed '/^$/d' | grep -v '^PathPrefix$' || true)
  check_eq "All path matches use PathPrefix (or the default)" "$bad_types" ""
fi

# --- Backend Services -------------------------------------------------------
for svc in stable canary; do
  port=$(kubectl -n "$NS" get service "$svc" \
    -o jsonpath='{.spec.ports[0].port}' 2>/dev/null || true)
  check_eq "Service $svc exists with port 80" "$port" "80"
done

summary
