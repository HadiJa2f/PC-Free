#!/usr/bin/env bash
# Start/recreate the test Windows container using the persistent workspace disk.
# This script never deletes guest data.
set -euo pipefail

cd "$(dirname "$0")/.."
COMPOSE_FILE="windows-test.yml"
CONTAINER="pc-free-windows-test"
WAIT_SECONDS="${WAIT_SECONDS:-600}"

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

[[ -f .env ]] || die ".env is missing. Create it from .env.example and set Windows credentials."
[[ -f "$COMPOSE_FILE" ]] || die "$COMPOSE_FILE is missing. Restore the local test Compose file; do not use the main VM config."
for key in WINDOWS_USERNAME WINDOWS_PASSWORD; do
  value="$(sed -n "s/^${key}=//p" .env | tail -n 1)"
  [[ -n "$value" ]] || die "$key is missing or empty in .env."
  case "$key:$value" in
    WINDOWS_USERNAME:ChooseAWindowsUsername|WINDOWS_PASSWORD:ChooseAStrongPassword)
      die "$key still has its example placeholder."
      ;;
  esac
done

[[ -e /dev/kvm ]] || die "/dev/kvm not found."
docker info >/dev/null 2>&1 || die "Docker daemon is not available."
docker compose --env-file .env -f "$COMPOSE_FILE" config --quiet || die "Test Compose configuration is invalid."

state="$(docker inspect "$CONTAINER" --format '{{.State.Status}}' 2>/dev/null || true)"
if [[ "$state" == "running" ]]; then
  echo "Test Windows container is already running; leaving it untouched."
else
  if [[ -f windows-test-data/data.img ]]; then
    printf 'Existing test Windows disk found: '
    du -h windows-test-data/data.img | cut -f1
    echo "Reusing the existing test disk. No disk files will be deleted."
  else
    echo "No test disk found; dockurr/windows may begin a fresh installation."
  fi
  started_at="$(date -u +%Y-%m-%dT%H:%M:%S.%NZ)"
  docker compose --env-file .env -f "$COMPOSE_FILE" up -d
  echo "Waiting for Windows to report a successful boot..."
  elapsed=0
  while :; do
    logs="$(docker logs --since "$started_at" "$CONTAINER" 2>&1 || true)"
    if grep -Fq "Windows started successfully" <<<"$logs"; then
      break
    fi
    state="$(docker inspect "$CONTAINER" --format '{{.State.Status}}' 2>/dev/null || true)"
    [[ "$state" == "running" ]] || die "Test container state is '$state'. Inspect: docker logs $CONTAINER --tail=80"
    (( elapsed < WAIT_SECONDS )) || die "Timed out waiting for Windows startup. Inspect: docker logs $CONTAINER --tail=80"
    sleep 5
    elapsed=$((elapsed + 5))
  done
fi

echo "Waiting for the Windows guest RDP service on port 3389..."
python3 - <<'PY'
import socket, time, sys
deadline = time.time() + 600
while time.time() < deadline:
    try:
        with socket.create_connection(("127.0.0.1", 13389), timeout=3):
            print("Windows RDP is responding.")
            sys.exit(0)
    except OSError:
        time.sleep(5)
print("Timed out waiting for Windows RDP.")
sys.exit(1)
PY

echo "Test Windows is ready. RDP is published on Codespace port 13389."
