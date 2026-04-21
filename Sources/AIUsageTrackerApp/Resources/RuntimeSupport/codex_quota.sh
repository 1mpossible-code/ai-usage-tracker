#!/bin/bash
# Fetch Codex quota via app-server RPC
# Usage: ./codex_quota.sh

CODEX_BIN="${CODEX_BIN:-${1:-/opt/homebrew/bin/codex}}"
OUT_FILE=$(mktemp)

trap "rm -f '$OUT_FILE'" EXIT

# Start app-server, capture output
{
    echo '{"jsonrpc":"2.0","id":0,"method":"initialize","params":{"clientInfo":{"name":"AIUsageTracker","version":"0.1.0"}}}'
    echo '{"jsonrpc":"2.0","id":1,"method":"account/read","params":{"refreshToken":false}}'
    echo '{"jsonrpc":"2.0","id":2,"method":"account/rateLimits/read"}'
    sleep 2
} | "$CODEX_BIN" app-server > "$OUT_FILE" 2>/dev/null &
PID=$!

# Wait up to 5 seconds for all 3 responses
for i in {1..50}; do
    sleep 0.1
    if grep -q '"id":2' "$OUT_FILE" 2>/dev/null; then
        kill $PID 2>/dev/null
        wait $PID 2>/dev/null
        cat "$OUT_FILE"
        exit 0
    fi
done

# Timeout
kill $PID 2>/dev/null
wait $PID 2>/dev/null
cat "$OUT_FILE"
exit 1
