#!/usr/bin/env bash
# Validates the "StorageClass" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

check_eq "StorageClass local-storage uses provisioner rancher.io/local-path" \
  "$(kubectl get storageclass local-storage -o jsonpath='{.provisioner}' 2>/dev/null || true)" \
  "rancher.io/local-path"

check_eq "StorageClass local-storage uses volumeBindingMode WaitForFirstConsumer" \
  "$(kubectl get storageclass local-storage \
    -o jsonpath='{.volumeBindingMode}' 2>/dev/null || true)" \
  "WaitForFirstConsumer"

check_eq "StorageClass local-storage is marked as the default class" \
  "$(kubectl get storageclass local-storage \
    -o jsonpath='{.metadata.annotations.storageclass\.kubernetes\.io/is-default-class}' \
    2>/dev/null || true)" \
  "true"

default_count=$(kubectl get storageclass \
  -o jsonpath='{range .items[*]}{.metadata.name}{" "}{.metadata.annotations.storageclass\.kubernetes\.io/is-default-class}{"\n"}{end}' \
  2>/dev/null | awk '$2 == "true" { n++ } END { print n + 0 }')
check_eq "Exactly one default StorageClass exists" "$default_count" "1"

summary
