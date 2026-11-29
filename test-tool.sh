#!/bin/bash
# Quick tool caller - reuse session from SSE
BASE="https://web-mcp.koyeb.app"
TOKEN="c8df41c9-efdb-45dc-8982-6ea0be4bf9e3"
SSE_URL="$BASE/sse/$TOKEN"
SSE_LOG="/tmp/mcp_sse_$$"

cleanup() { kill $SSE_PID 2>/dev/null; rm -f "$SSE_LOG"; }
trap cleanup EXIT

touch "$SSE_LOG"
(timeout 20 curl -sN "$SSE_URL" > "$SSE_LOG" 2>&1) &
SSE_PID=$!
sleep 2
SESSION_ID=$(grep "sessionId" "$SSE_LOG" | head -1 | sed 's/.*sessionId=//' | tr -d '\r\n')
MSG_URL="$BASE/message?sessionId=$SESSION_ID"
echo "Session: $SESSION_ID" >&2

send() { curl -s -X POST "$MSG_URL" -H "Content-Type: application/json" -d "$1" > /dev/null 2>&1; }
send '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"test","version":"1.0"}}}'
sleep 1
send '{"jsonrpc":"2.0","method":"notifications/initialized"}'
sleep 1

TOOL="$1"
ARGS="${2:-{}}"
echo "Calling: $TOOL" >&2
> "$SSE_LOG"
send "{\"jsonrpc\":\"2.0\",\"id\":3,\"method\":\"tools/call\",\"params\":{\"name\":\"$TOOL\",\"arguments\":$ARGS}}"
sleep 8

echo "=== Raw SSE lines ==="
cat "$SSE_LOG"
