#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
PID_FILE=".pc-free-panel.pid"
LOG_FILE=".pc-free-panel.log"
TOKEN_FILE=".pc-free-panel-token"
if [[ -f "$PID_FILE" ]] && kill -0 "$(cat "$PID_FILE")" 2>/dev/null; then
  echo "PC-Free panel is already running."
else
  rm -f "$PID_FILE"
  nohup node scripts/panel-server.js >>"$LOG_FILE" 2>&1 </dev/null &
  echo $! >"$PID_FILE"
fi
for _ in $(seq 1 15); do
  if [[ -s "$TOKEN_FILE" ]] && kill -0 "$(cat "$PID_FILE")" 2>/dev/null; then break; fi
  sleep 1
done
if [[ ! -s "$TOKEN_FILE" ]]; then echo "ERROR: panel did not start. Check $LOG_FILE" >&2; exit 1; fi
echo
echo "PC-Free Control Panel is running on port 8787."
echo "In the Codespaces PORTS tab, open port 8787 (keep its visibility PRIVATE)."
echo "Panel access token:"
cat "$TOKEN_FILE"
echo
echo "The token is stored locally in $TOKEN_FILE and is excluded from Git."
