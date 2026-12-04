#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
diff -u tests/results/ship.md <(bash scripts/render-results.sh tests/results/ship.json)
echo "render-results: ok"
