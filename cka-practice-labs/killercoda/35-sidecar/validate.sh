#!/usr/bin/env bash
# Validates the "Sidecar" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

DEPLOY=wordpress

check "Deployment wordpress rolls out successfully" \
  kubectl rollout status deployment/"$DEPLOY" --timeout=120s

sidecar_image=$(kubectl get deployment "$DEPLOY" \
  -o jsonpath='{.spec.template.spec.containers[?(@.name=="sidecar")].image}' 2>/dev/null || true)
check_eq "Sidecar container uses image busybox:stable" "$sidecar_image" "busybox:stable"

sidecar_command=$(kubectl get deployment "$DEPLOY" \
  -o jsonpath='{range .spec.template.spec.containers[?(@.name=="sidecar")].command[*]}{@}{"\n"}{end}' \
  2>/dev/null || true)
check_eq "Sidecar container runs tail -f /var/log/wordpress.log" \
  "$sidecar_command" $'/bin/sh\n-c\ntail -f /var/log/wordpress.log'

sidecar_mount=$(kubectl get deployment "$DEPLOY" \
  -o jsonpath='{.spec.template.spec.containers[?(@.name=="sidecar")].volumeMounts[?(@.mountPath=="/var/log")].name}' \
  2>/dev/null || true)
wordpress_mount=$(kubectl get deployment "$DEPLOY" \
  -o jsonpath='{.spec.template.spec.containers[?(@.name=="wordpress")].volumeMounts[?(@.mountPath=="/var/log")].name}' \
  2>/dev/null || true)
check "WordPress and sidecar share a volume mounted at /var/log" \
  bash -c '[[ -n "$1" && "$1" == "$2" ]]' _ "$sidecar_mount" "$wordpress_mount"

empty_dir=$(kubectl get deployment "$DEPLOY" \
  -o jsonpath="{.spec.template.spec.volumes[?(@.name==\"$sidecar_mount\")].emptyDir}" \
  2>/dev/null || true)
check "The shared /var/log volume is an emptyDir" test -n "$empty_dir"

summary
