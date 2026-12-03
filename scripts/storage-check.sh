#!/usr/bin/env bash
# Read-only storage report for the PC-Free Codespace.
# It changes nothing: it only shows free space, the space the Windows disk files really
# use on the host, and memory.
# Exit status: 0 = OK, 1 = free space on /workspaces is below the warning level.
# Usage: bash scripts/storage-check.sh        (warning level: WARN_GB=8 by default)
set -euo pipefail

cd "$(dirname "$0")/.."
WARN_GB="${WARN_GB:-8}"
SUDO=""
[[ $EUID -eq 0 ]] || SUDO="sudo"

echo "== Filesystems =="
df -h /workspaces /tmp

echo
echo "== Windows disk files (first column = space really used on the host) =="
for dir in windows-test-data windows-data /tmp/windows-test-scratch; do
  if $SUDO test -d "$dir"; then
    echo "-- $dir"
    $SUDO ls -lhs "$dir" | sed 's/^/   /'
  fi
done

echo
echo "== Memory =="
free -h | sed -n '1,2p'

avail_kb="$(df --output=avail -k /workspaces | tail -n 1 | tr -d ' ')"
warn_kb=$(( WARN_GB * 1024 * 1024 ))
echo
if (( avail_kb < warn_kb )); then
  printf 'WARNING: only %s GB free on /workspaces (warning level: %s GB).\n' "$(( avail_kb / 1024 / 1024 ))" "$WARN_GB"
  echo "Avoid large downloads or disk growth in Windows. Do not delete guest files or run broad Docker cleanup."
  exit 1
fi
printf 'OK: %s GB free on /workspaces (warning level: %s GB).\n' "$(( avail_kb / 1024 / 1024 ))" "$WARN_GB"
