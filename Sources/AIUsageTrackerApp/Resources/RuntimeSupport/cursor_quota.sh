#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PY_SCRIPT_API="$SCRIPT_DIR/scripts/fetch_cursor_quota.py"

if ! command -v python3 >/dev/null 2>&1; then
  echo '{"provider":"cursor","status":"error","message":"python3 is required"}'
  exit 0
fi

# Use API-only mode (no Playwright)
python3 "$PY_SCRIPT_API" "$@"
