#!/usr/bin/env bash
# Stop the container ONLY after Windows has been shut down inside the guest.
set -euo pipefail

if [[ "${1:-}" != "--windows-shutdown-confirmed" ]]; then
  cat >&2 <<'MSG'
Refusing to stop the container without confirmation.

First shut Windows down from inside the Windows Start menu:
  Start -> Power -> Shut down

Then run:
  bash scripts/stop.sh --windows-shutdown-confirmed

This script does not shut down Windows from inside the guest. It only stops
the Docker container after you confirm that the guest OS is already shut down.
MSG
  exit 2
fi

status="$(docker inspect windows --format '{{.State.Status}}' 2>/dev/null || echo missing)"
case "$status" in
  missing) echo "No 'windows' container exists; nothing to stop."; exit 0 ;;
  exited|created) echo "Container is already stopped (status: $status)."; exit 0 ;;
  running) ;;
  *) printf 'Unexpected container status: %s\n' "$status" >&2; exit 1 ;;
esac

echo "Stopping the already-shut-down Windows container (maximum wait: 120s)..."
docker stop --timeout 120 windows >/dev/null
status="$(docker inspect windows --format '{{.State.Status}}' 2>/dev/null || echo missing)"
[[ "$status" == "exited" ]] || { printf 'ERROR: expected exited status, got %s\n' "$status" >&2; exit 1; }
echo "Container stopped. It is now safe to stop (not delete) the Codespace."
