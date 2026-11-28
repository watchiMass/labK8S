#!/usr/bin/env bash
set -euo pipefail

sudo systemctl disable --now cri-docker.service cri-docker.socket 2>/dev/null || true
echo "cri-docker is stopped and disabled. The cri-dockerd package is kept so as not to break another lab."
