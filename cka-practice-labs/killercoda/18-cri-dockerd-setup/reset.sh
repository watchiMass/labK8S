#!/usr/bin/env bash
set -euo pipefail

sudo systemctl disable --now cri-docker.service cri-docker.socket 2>/dev/null || true
echo "cri-docker is stopped and disabled. Manually installed binaries and units are kept."
