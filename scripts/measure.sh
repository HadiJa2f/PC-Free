#!/usr/bin/env bash
# Read-only diagnostic snapshot. Run while Windows is experiencing slowness.
set -u
cd "$(dirname "$0")/.."

hr() { printf '\n== %s ==\n' "$1"; }

hr "Host CPU and memory"
printf 'Host vCPUs: '; nproc
free -h
uptime

hr "Linux pressure stall information (PSI)"
for resource in cpu memory io; do
  if [[ -r "/proc/pressure/$resource" ]]; then
    printf '[%s]\n' "$resource"
    cat "/proc/pressure/$resource"
  else
    printf '[%s] PSI unavailable\n' "$resource"
  fi
done

hr "Swap configuration"
if command -v swapon >/dev/null 2>&1; then
  swapon --show || true
else
  echo "swapon command unavailable"
fi

hr "Windows container and RDP status"
if docker inspect windows >/dev/null 2>&1; then
  docker inspect windows --format 'Container={{.State.Status}} | StartedAt={{.State.StartedAt}} | RestartCount={{.RestartCount}}'
  docker port windows 2>/dev/null || true
  if timeout 3 bash -c '</dev/tcp/127.0.0.1/3389' 2>/dev/null; then
    echo "RDP TCP port 3389: reachable from the Codespace host"
  else
    echo "RDP TCP port 3389: not reachable from the Codespace host"
  fi
else
  echo "Windows container not found."
fi

hr "Windows container resource snapshot"
if docker inspect windows >/dev/null 2>&1; then
  docker stats --no-stream windows || true
else
  echo "Windows container not found."
fi

hr "KVM"
[[ -e /dev/kvm ]] && echo "/dev/kvm is present" || echo "/dev/kvm is MISSING"

hr "Filesystem capacity"
df -h /workspaces /tmp 2>/dev/null || df -h
if [[ -f windows-data/data.img ]]; then
  echo "Windows disk file allocation (du; not its virtual capacity):"
  du -h windows-data/data.img
else
  echo "windows-data/data.img not found in the repository workspace."
fi

hr "Docker data root"
docker info --format 'DockerRootDir={{.DockerRootDir}}' 2>/dev/null || echo "Docker info unavailable"

cat <<'GUIDE'

How to interpret this snapshot:
- Sustained high container CPU usage can indicate CPU contention, but is not
  by itself proof that adding vCPUs will help.
- Elevated memory PSI (especially some/full avg10) indicates tasks are
  stalling while waiting for memory. Check available RAM and active swap use.
- Elevated IO PSI can indicate storage pressure or slow disk operations.
- If host/container CPU, memory, and IO show little pressure while RDP lags,
  investigate the RDP/port-forward path, local network, display encoding, and
  client device. This snapshot cannot prove that the network is the cause.
- Do not change resource limits based on one snapshot; compare measurements
  taken during both normal and slow periods.
GUIDE
