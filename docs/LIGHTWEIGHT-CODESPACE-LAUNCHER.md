# Lightweight Codespace launcher — status and handover

**Status: historical notes only. Do not use this file as an installation or migration
procedure.** The operational source of truth for the Windows test VM is
[WINDOWS-VM-OPERATIONS.md](WINDOWS-VM-OPERATIONS.md).

## Why this page is no longer an operating guide

The previous version described a completed migration on branch `reduce-disk-usage`,
a Codespace named `effective-robot-96xx596475vg37w4q`, and a 4-vCPU / 16-GB host.
Those statements describe an earlier environment and must not be applied to the
current `main` branch or the newly created Codespace.

The old instructions also described the tracked launcher as if it automatically
targeted the current environment. It does not: the current tracked
`connect/PC-Free-Test-Connect.ps1` still contains the old Codespace name as a
hard-coded value. Do not run that tracked launcher until its target and behavior
have been deliberately reviewed and updated.

## Current destination snapshot

The new Codespace inspected on 24 December 2026 is:

- Codespace name: `cautious-palm-tree-xr4x64x5rpgpcpjgp`
- Repository: `HadiJa2f/PC-Free`
- Branch after synchronization: `main`, commit `c5217db`
- Host: 2 vCPU and 7.8 GiB RAM
- `/workspaces`: 32 GB total, about 29 GB free at inspection
- `/tmp`: 44 GB total, about 38 GB free at inspection
- `/dev/kvm`: present
- Docker: no containers existed at the initial inspection
- Windows guest directory, local `.env`, and local `windows-test.yml`: absent
  at the initial inspection

The user selected West Europe during creation, but the exact region was not
independently confirmed from Codespaces metadata. Do not treat it as verified.

These are point-in-time observations, not guaranteed machine specifications.
Recheck the host before provisioning.

## Windows data and migration status

The new Codespace did not contain the previous Windows guest disk at the time
of inspection. Synchronizing Git only updates repository files; it does not
copy `windows-test-data/`, `.env`, or `windows-test.yml` from another Codespace.

The original Windows disk must be treated as irreplaceable until a separate,
independent backup has been created and verified. Do not delete, rebuild, reset,
move, overwrite, or reinstall over the source disk. Do not initialize a new
Windows installation in the destination if the goal is to preserve the existing
installation.

Follow the migration checklist and destructive-operation warnings in
[WINDOWS-VM-OPERATIONS.md](WINDOWS-VM-OPERATIONS.md), especially sections 8 and 10.

## Launcher status

The tracked launcher files are:

- `connect/PC-Free-Test-Connect.cmd`
- `connect/PC-Free-Test-Connect.ps1`

The PowerShell file currently targets the historical Codespace
`effective-robot-96xx596475vg37w4q`. The user also has a separately maintained
local launcher pair named `PC-Free-Connect.cmd` and `PC-Free-Connect.ps1`;
those files are not the same as the tracked pair. Do not overwrite or replace
the working local launcher based on assumptions about the tracked version.

Before changing or using either launcher, compare its actual contents, target
Codespace, branch update behavior, ports, and readiness checks.

## Port and resource reference

The current tracked test Compose template publishes:

- Container web viewer port 8006 as Codespace port 18006
- Container RDP port 3389 as Codespace port 13389

The template currently requests 10 GB guest RAM and 4 guest CPUs. Those
allocations exceed the newly inspected host's 7.8 GiB RAM and 2 vCPU. The
template must not be used unchanged on that host. Select compatible guest
resources and validate them before starting Windows.

## Safe read-only checks

From the repository root:

```bash
git branch --show-current
git status --short --branch
nproc
free -h
df -h /workspaces /tmp
docker ps -a
docker info --format 'DockerRootDir={{.DockerRootDir}}'
test -e /dev/kvm && ls -l /dev/kvm
ls -ld windows-test-data .env windows-test.yml 2>&1
```

For all provisioning, storage, shutdown, migration, backup, and recovery
procedures, use [WINDOWS-VM-OPERATIONS.md](WINDOWS-VM-OPERATIONS.md).
