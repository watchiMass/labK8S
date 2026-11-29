#!/usr/bin/env bash
# Validates the "CRDs" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

RESOURCES_FILE="$HOME/resources.yaml"
SUBJECT_FILE="$HOME/subject.yaml"

check "~/resources.yaml exists and is not empty" test -s "$RESOURCES_FILE"
check_contains "~/resources.yaml lists cert-manager.io CRDs" \
  "$(cat "$RESOURCES_FILE" 2>/dev/null || true)" "cert-manager.io"

check "~/subject.yaml exists and is not empty" test -s "$SUBJECT_FILE"
check "~/subject.yaml documents the Certificate kind" \
  bash -c '[[ -f "$1" ]] && grep -qi "Certificate" "$1"' _ "$SUBJECT_FILE"
check "~/subject.yaml documents the subject field" \
  bash -c '[[ -f "$1" ]] && grep -qi "subject" "$1"' _ "$SUBJECT_FILE"

summary
