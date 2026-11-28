#!/usr/bin/env bash
# Checks the structure of the imported Killercoda exercises.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
count=0

for lab in "$ROOT"/*/; do
  [[ -d "$lab" ]] || continue
  lab="${lab%/}"
  name="$(basename "$lab")"

  for file in README.md setup.sh validate.sh reset.sh solution.md; do
    [[ -s "$lab/$file" ]] || { echo "Missing or empty file: $lab/$file" >&2; exit 1; }
  done
  for file in setup.sh validate.sh reset.sh; do
    bash -n "$lab/$file" || { echo "Invalid Bash syntax: $lab/$file" >&2; exit 1; }
    [[ -x "$lab/$file" ]] || { echo "Script is not executable: $lab/$file" >&2; exit 1; }
  done

  grep -q 'set -euo pipefail' "$lab/validate.sh" \
    || { echo "validate.sh must use set -euo pipefail: $lab" >&2; exit 1; }
  grep -q '^# ' "$lab/README.md" \
    || { echo "README.md has no level-1 title: $lab" >&2; exit 1; }
  if grep -q '/root/' "$lab"/*.sh "$lab/README.md"; then
    echo "/root/ paths are forbidden (use \$HOME or \$STATE_DIR): $lab" >&2
    exit 1
  fi
  if [[ -e "$lab/question.md" || -e "$lab/cleanup.sh" ]]; then
    echo "Legacy question.md/cleanup.sh convention found: $lab" >&2
    exit 1
  fi

  count=$((count + 1))
done

[[ $count -eq 49 ]] || { echo "Expected 49 scenarios, found: $count" >&2; exit 1; }
echo "OK: $count scenarios, five required files, valid Bash syntax."
