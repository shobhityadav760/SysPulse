#!/usr/bin/env bash
set -euo pipefail

# Project 04 - Smoke test for health-report.sh
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

bash -n "$SCRIPT_DIR/health-report.sh"
"$SCRIPT_DIR/health-report.sh" --report-dir "$TMP_DIR" >/dev/null

REPORT="$(find "$TMP_DIR" -name 'health-*.txt' | head -n 1)"
[[ -n "$REPORT" && -s "$REPORT" ]]
echo "[PASS] Generated non-empty health report: $(basename "$REPORT")"
