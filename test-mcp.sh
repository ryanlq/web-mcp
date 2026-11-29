#!/bin/bash
# Test MCP tools via SSE protocol
# Uses background SSE listener + foreground POST requests

BASE="https://web-mcp.koyeb.app"
TOKEN="c8df41c9-efdb-45dc-8982-6ea0be4bf9e3"
SSE_URL="$BASE/sse/$TOKEN"
RESPONSE_FILE="/tmp/mcp_response_$$"
SSE_LOG="/tmp/mcp_sse_$$"

cleanup() {
  kill $SSE_PID 2>/dev/null
  rm -f "$RESPONSE_FILE" "$SSE_LOG"
}
trap cleanup EXIT

# Start SSE listener in background, save all events to log
touch "$SSE_LOG"
(timeout 20 curl -sN "$SSE_URL" > "$SSE_LOG" 2>&1) &
SSE_PID=$!

# Wait for endpoint event to get session ID
sleep 2
SESSION_ID=$(grep "sessionId" "$SSE_LOG" | head -1 | sed 's/.*sessionId=//' | tr -d '\r\n')
echo "Session: $SESSION_ID"

if [ -z "$SESSION_ID" ]; then
  echo "ERROR: Failed to get session ID"
  cat "$SSE_LOG"
  exit 1
fi

MSG_URL="$BASE/message?sessionId=$SESSION_ID"

send() {
  curl -s -X POST "$MSG_URL" \
    -H "Content-Type: application/json" \
    -d "$1" > /dev/null 2>&1
}

# Initialize
echo "Initializing..."
send '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"test","version":"1.0"}}}'
sleep 1
send '{"jsonrpc":"2.0","method":"notifications/initialized"}'
sleep 1

# List tools
echo "Listing tools..."
send '{"jsonrpc":"2.0","id":2,"method":"tools/list"}'
sleep 2
echo "=== Tools List ==="
grep '"method"' "$SSE_LOG" > /dev/null || true
# Extract tool list from SSE log
python3 -c "
import sys, json
for line in open('$SSE_LOG'):
    line = line.strip()
    if line.startswith('data: '):
        try:
            msg = json.loads(line[6:])
            if 'result' in msg and 'tools' in msg.get('result', {}):
                tools = msg['result']['tools']
                for t in tools:
                    print(f\"  {t['name']}: {t.get('description', '(no desc)')}\")
                break
        except:
            pass
"

TOOL="$1"
ARGS="${2:-{}}"

if [ -n "$TOOL" ]; then
  echo ""
  echo "=== Calling: $TOOL ==="
  > "$SSE_LOG"  # Clear log
  send "{\"jsonrpc\":\"2.0\",\"id\":3,\"method\":\"tools/call\",\"params\":{\"name\":\"$TOOL\",\"arguments\":$ARGS}}"
  sleep 5

  # Extract and display response
  python3 -c "
import sys, json
for line in open('$SSE_LOG'):
    line = line.strip()
    if line.startswith('data: '):
        try:
            msg = json.loads(line[6:])
            if 'result' in msg:
                result = msg['result']
                content = result.get('content', [])
                for c in content:
                    if c.get('type') == 'text':
                        text = c['text']
                        if len(text) > 2000:
                            print(text[:2000] + '... (truncated)')
                        else:
                            print(text)
                    elif c.get('type') == 'image':
                        print(f'[IMAGE: {c[\"mimeType\"]}, {len(c[\"data\"])} chars base64]')
                isError = result.get('isError', False)
                if isError:
                    print('ERROR RESPONSE')
                break
        except:
            pass
" 2>&1
fi
