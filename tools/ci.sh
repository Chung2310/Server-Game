#!/usr/bin/env bash
set -euo pipefail
node server/db/check_config.mjs
node server/db/check_admin.mjs
timeout 90 godot --headless --fixed-fps 60 --script tools/check_simulation.gd
godot --headless --script server/main.gd -- --bind=127.0.0.1 --port=24581 --test-match >/tmp/arena.log 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true; cat /tmp/arena.log' EXIT
ready() {
  grep -qF 'ROOM SERVER READY' /tmp/arena.log &&
  grep -qF 'MongoDB accounts ready' /tmp/arena.log
}
for attempt in {1..60}; do
  ready && break
  kill -0 "$pid"
  sleep 1
done
ready
timeout 60 node tools/check_accounts.mjs
timeout 60 node tools/check_progress.mjs
timeout 240 node tools/check_server.mjs ws://127.0.0.1:24581
