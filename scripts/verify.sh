#!/usr/bin/env bash
# Полный гейт. Только на вехах. Пишет build/verify_report.json.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 1
mkdir -p build
exec python3 scripts/gate.py "$@"
