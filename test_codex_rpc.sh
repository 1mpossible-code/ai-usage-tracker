#!/bin/bash
set -e

TEMP_FILE=$(mktemp)
cat > "$TEMP_FILE" << 'EOF'
{"jsonrpc":"2.0","id":0,"method":"initialize","params":{"clientInfo":{"name":"AI Usage Tracker","version":"0.1.0"}}}
{"jsonrpc":"2.0","id":1,"method":"account/read","params":{"refreshToken":false}}
{"jsonrpc":"2.0","id":2,"method":"account/rateLimits/read"}
EOF

echo "=== Request file content ==="
cat "$TEMP_FILE"
echo ""
echo "=== Running codex app-server ==="
timeout 8 /opt/homebrew/bin/codex -s read-only -a untrusted app-server < "$TEMP_FILE"
echo ""
echo "=== Exit code: $? ==="
rm -f "$TEMP_FILE"
