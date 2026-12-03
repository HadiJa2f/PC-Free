# GitHub Codespaces: Windows persistence and recovery

This document describes the **current PC-Free test VM**, migrated and validated on
3 December 2026. The older `windows10.yml` / `windows-data/` instructions below have
been replaced by the lightweight test setup. For the complete operational guide, see
[`docs/LIGHTWEIGHT-CODESPACE-LAUNCHER.md`](LIGHTWEIGHT-CODESPACE-LAUNCHER.md).

## Current tested configuration

- Repository: `HadiJa2f/PC-Free`, branch: `main`.
- Codespace: `effective-robot-96xx596475vg37w4q`.
- Machine: 4 vCPU, 16 GB RAM, 32 GB persistent workspace storage.
- Dev container: `mcr.microsoft.com/devcontainers/base:ubuntu-24.04`, with Docker-in-Docker and SSH features.
- Windows container: `pc-free-windows-test`, image `dockurr/windows`.
- Windows guest allocation: 10 GB RAM, 4 vCPU; virtual system disk capacity: 64 GB.
- Persistent Windows data: `/workspaces/PC-Free/windows-test-data/`, mounted at `/storage`.
- Local Compose file: `windows-test.yml`; tracked template: `windows-test.example.yml`.
- Private credentials: local `.env`; never commit or print it.
- Docker data root: `/var/lib/docker` on the persistent Codespace volume.
- Codespaces ports: web viewer 18006 and RDP 13389.
- Container restart policy: `no` (intentional).

The local launcher is `connect/PC-Free-Test-Connect.cmd` with
`connect/PC-Free-Test-Connect.ps1`. The tested launcher updates the workspace from
`origin/main`, starts the existing VM disk through `scripts/start-test.sh`, and
opens the web viewer and RDP tunnels.

## What persists

The Windows virtual disk and its companion VM state are stored in the repository
workspace under `windows-test-data/`. The Codespaces workspace persists across a
normal Codespace stop and resume. Docker's runtime data is under `/var/lib/docker`
in this setup; it is separate from the Windows disk, but is on the persistent
Codespace storage. Docker containers or images may still need to be recreated after
a rebuild or environment change.

Do not confuse the guest's 64 GB virtual disk capacity with physical free space.
At the 3 December 2026 measurement, `/workspaces` had 32 GB total, about 16 GB
used and 15 GB free. The Windows disk image occupied about 13–14 GB on the host.
These are historical measurements, not live guarantees. Run:

```bash
bash scripts/storage-check.sh
docker info --format 'DockerRootDir={{.DockerRootDir}}'
```

Keep at least 8 GB free on `/workspaces`. Avoid growing or filling the Windows
system disk beyond what the host filesystem can safely store. Do not use broad
Docker prune commands to solve a storage warning.

## Start and stop safely

Use the local `PC-Free-Test-Connect.cmd` launcher for normal startup. It starts
the Codespace if needed, updates the repository from `main`, invokes
`scripts/start-test.sh`, and connects to the existing guest. The startup helper
reuses `windows-test-data/data.img`; it does not reinstall or erase Windows.

To shut down, first use Windows Start → Power → Shut down inside the guest. Confirm
the container is stopped:

```bash
docker inspect pc-free-windows-test --format 'Status={{.State.Status}} | RestartPolicy={{.HostConfig.RestartPolicy.Name}}'
```

Expected state after guest shutdown:

```text
Status=exited | RestartPolicy=no
```

Leave the Codespace running if you only want Windows to remain off. Do not change
the restart policy to `unless-stopped`: that can restart the VM after guest
shutdown. To start it again, use the local launcher.

## Independent backup status

**An independent, verified backup has not yet been created.** The active
`windows-test-data/` directory is currently the only known copy of the Windows
guest disk. Do not enable or initialize the optional second disk, change storage
layout, rebuild, or delete this Codespace until an independent backup has been
created and its integrity has been checked.

The backup must be stored outside the active Windows data directory and outside
the same failure domain as the only copy. Create it only after Windows is shut
down and the container has exited. Verify the copied image (for example, with a
SHA-256 checksum comparison) before treating the backup as usable. Do not commit
the image or credentials to Git.

The optional scratch disk described in
[`docs/LIGHTWEIGHT-CODESPACE-LAUNCHER.md`](LIGHTWEIGHT-CODESPACE-LAUNCHER.md)
is disposable and is **not** a backup. It is intended only for recreatable files
and caches after the independent backup has been verified.

## Critical safety rules

- Never run `docker compose down -v`, `docker volume rm`, or volume-prune commands.
- Never delete, move, or overwrite `windows-test-data/` or `data.img` as a
  troubleshooting shortcut.
- Never commit `.env`, credentials, or Windows disk images.
- Do not stop/delete/rebuild the only Codespace while it contains the only copy
  of the Windows disk.
- Before any storage change, inspect the target path and confirm a verified
  independent backup exists.
