#!/usr/bin/env bash
# Calls /work once per second, N times (default 20), so every export interval sees activity.
set -euo pipefail
N="${1:-20}"
for i in $(seq "$N"); do
  curl -sf localhost:8080/work >/dev/null || echo "request $i failed"
  sleep 1
done
echo "done ($N requests)"
