#!/usr/bin/env bash
# Start/recreate Windows using the persistent ./windows-data disk.
# This script never deletes guest data.
set -euo pipefail

cd "$(dirname "$0")/.."
COMPOSE_FILE="windows10.yml"
WAIT_SECONDS="${WAIT_SECONDS:-600}"
SUCCESS_MSG="Windows started successfully"

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

[[ "$WAIT_SECONDS" =~ ^[0-9]+$ ]] && (( WAIT_SECONDS > 0 )) || die "WAIT_SECONDS must be a positive integer."

if [[ ! -f .env ]]; then
  [[ -f .env.example ]] || die ".env.example is missing."
  cp .env.example .env
  chmod 600 .env
  die ".env was created from .env.example. Set WINDOWS_USERNAME and WINDOWS_PASSWORD, then run this script again."
fi

for key in WINDOWS_USERNAME WINDOWS_PASSWORD; do
  value="$(sed -n "s/^${key}=//p" .env | tail -n 1)"
  [[ -n "$value" ]] || die "$key is missing or empty in .env."
  case "$key:$value" in
    WINDOWS_USERNAME:ChooseAWindowsUsername|WINDOWS_PASSWORD:ChooseAStrongPassword)
      die "$key still has its example placeholder. Edit .env first."
      ;;
  esac
done

if [[ ! -f "$COMPOSE_FILE" ]]; then
  [[ -f windows10.example.yml ]] || die "Neither $COMPOSE_FILE nor windows10.example.yml exists."
  cp windows10.example.yml "$COMPOSE_FILE"
  printf 'Created %s from windows10.example.yml. Review it before continuing.\n' "$COMPOSE_FILE"
fi

[[ -e /dev/kvm ]] || die "/dev/kvm not found. This Codespace may not support KVM."
docker info >/dev/null 2>&1 || die "Docker daemon is not available."
docker compose -f "$COMPOSE_FILE" config --quiet || die "Compose configuration is invalid."

# If the container is already running, do not wait for a new startup log:
# that log belongs to the earlier boot. The panel separately checks RDP readiness.
existing_state="$(docker inspect windows --format '{{.State.Status}}' 2>/dev/null || echo missing)"
if [[ "$existing_state" == "running" ]]; then
  echo "Windows container is already running; leaving it untouched."
  echo "The control panel will continue checking whether RDP is ready."
  exit 0
fi

if [[ -f windows-data/data.img ]]; then
  printf 'Existing Windows disk found: '
  du -h windows-data/data.img | cut -f1
  echo "Reusing the existing disk; it will not be deleted."
else
  echo "No windows-data/data.img found. This appears to be a first-time Windows installation."
fi

# Capture a timestamp BEFORE starting so old success messages cannot satisfy this run.
started_at="$(date -u +%Y-%m-%dT%H:%M:%S.%NZ)"
docker compose -f "$COMPOSE_FILE" up -d

printf 'Waiting up to %ss for a NEW success message from this start...\n' "$WAIT_SECONDS"
elapsed=0
while :; do
  logs="$(docker logs --since "$started_at" windows 2>&1 || true)"
  if grep -Fq "$SUCCESS_MSG" <<<"$logs"; then
    break
  fi

  state="$(docker inspect windows --format '{{.State.Status}}' 2>/dev/null || echo missing)"
  [[ "$state" == "running" ]] || die "Container state is '$state'. Inspect with: docker logs windows --tail=80"
  if (( elapsed >= WAIT_SECONDS )); then
    die "Timed out waiting for a fresh success message. Check: docker logs windows --since '$started_at'"
  fi
  sleep 5
  elapsed=$((elapsed + 5))
done

cat <<'MSG'

Windows reported successful startup.
  Web viewer: open forwarded port 8006 in the Codespaces Ports tab
  RDP tunnel: gh codespace ports forward 3389:3391 -c YOUR_CODESPACE_NAME
  RDP client : mstsc /v:127.0.0.1:3391
MSG
