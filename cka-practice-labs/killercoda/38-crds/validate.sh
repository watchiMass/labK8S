#!/usr/bin/env bash
set -euo pipefail
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"

test -s $HOME/resources.yaml
grep -q 'cert-manager.io' $HOME/resources.yaml
test -s $HOME/subject.yaml
grep -qi 'Certificate' $HOME/subject.yaml
grep -qi 'subject' $HOME/subject.yaml
echo "cert-manager CRD list and subject field documentation present."
