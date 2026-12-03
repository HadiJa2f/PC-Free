# PC-Free lightweight Codespace: setup, operation, and migration

This guide documents the completed migration of the Windows test VM on branch
`reduce-disk-usage`.

## Current environment

- **Active destination Codespace:** `effective-robot-96xx596475vg37w4q`
- Repository: `HadiJa2f/PC-Free`, branch: `reduce-disk-usage`
- Machine: 4 vCPU / 16 GB RAM / 32 GB workspace storage
- Windows guest allocation: 10 GB RAM and 4 vCPU
- Windows container: `pc-free-windows-test`
- Persistent guest data: `windows-test-data/` (64 GB virtual disk; about 13 GB allocated at migration)
- Compose file: local `windows-test.yml`; credentials: local `.env`
- Web viewer Codespace port: `18006`; RDP Codespace port: `13389`

The previous source Codespace `stunning-space-barnacle-qvxx4qvg76v52xpgj`
was retained after migration as a precaution. Do not delete it until a separate
backup/retirement decision has been made. The older Codespace
`ominous-parakeet-6vpp5gv797r73r6r5` had already been deleted before this
migration.

## Migration result

The complete `windows-test-data/` directory was copied from the stopped source
VM to the destination while preserving sparse-file allocation. The destination
was configured with a private `.env` (permissions 600) and a local
`windows-test.yml` configured for 10 GB RAM and 4 CPU cores.

The destination container started successfully. The Windows Boot Manager loaded
the existing disk, Windows reached the desktop, the previous files and
applications were confirmed present, and the one-click Remote Desktop launcher
successfully connected.

**Storage warning:** At the first successful destination boot, the workspace
had about 15 GB free. The Windows disk has 64 GB virtual capacity, with about
13 GB currently allocated. The container warned that more free host storage is
needed for future disk expansion. Monitor `df -h /workspaces` and avoid
large downloads or disk expansion until storage has been addressed. Do not
delete guest files or run broad Docker cleanup commands as a shortcut.

**Memory note:** The host reported about 15 GiB RAM. With the guest allocated
10 GB, the first post-boot snapshot showed about 3.2 GiB available to the host.
This worked during validation, but avoid running unnecessary heavy workloads
alongside Windows and monitor `free -h` / `docker stats`.

## One-time local requirements

- Windows with Microsoft Remote Desktop (`mstsc.exe`)
- GitHub CLI (`gh`) installed and authenticated to the account that owns
  this Codespace
- Codespaces permission for GitHub CLI. If needed, run:
  `gh auth refresh -s codespace`

## Start Windows and connect

1. Download both `connect/PC-Free-Test-Connect.cmd` and
   `connect/PC-Free-Test-Connect.ps1` from this branch into the same folder
   on your Windows computer.
2. Run `PC-Free-Test-Connect.cmd`. Keep the PowerShell file beside it.
3. The launcher checks and starts the active destination Codespace if it is
   stopped.
4. It updates the workspace from the `reduce-disk-usage` branch and runs
   `scripts/start-test.sh`.
5. The startup helper reuses `windows-test-data/data.img`; it does not
   delete, recreate, or reinstall the Windows guest disk.
6. The launcher creates private tunnels for the web viewer
   (`http://127.0.0.1:8807/`) and RDP (`127.0.0.1:13389`), then opens
   Microsoft Remote Desktop.

Sign in to the guest as `Free-PC` using the password configured inside that
Windows installation. The launcher does not need to know or store the Windows
password; the RDP client may remember it locally. Keep the launcher/tunnel
processes running while connected.

## Ports and storage layout

| Purpose | Guest/container port | Codespace published port | Local port |
|---|---:|---:|---:|
| Web viewer | 8006 | 18006 | 8807 |
| RDP | 3389 | 13389 | 13389 |

The guest disk and related VM state are stored in
`/workspaces/PC-Free/windows-test-data/`. The Compose file is
`windows-test.yml`; credentials are held in the local `.env` file. These
local files are intentionally excluded from Git.

## Safe shutdown and restart behavior

The validated test container is configured with Docker restart policy
`no`. This is intentional: shutting down Windows from inside the guest must
not cause Docker to start the Windows VM again automatically.

1. Shut Windows down from inside the guest using the Windows Start menu
   (Power → Shut down).
2. In the Codespace terminal, verify the container state and restart policy:

   ```bash
   docker inspect pc-free-windows-test --format 'Status={{.State.Status}} | RestartPolicy={{.HostConfig.RestartPolicy.Name}}'
   ```

3. The expected result is:

   ```text
   Status=exited | RestartPolicy=no
   ```

4. Leave the Codespace running if you only want Windows to remain off.
   Do not stop the Codespace unless you also intend to suspend the development
   environment.

To start Windows again, run the local `PC-Free-Test-Connect.cmd` launcher.
It checks/starts the Codespace when necessary, updates the workspace branch,
runs `scripts/start-test.sh`, reuses the existing `windows-test-data/data.img`,
and waits for the guest RDP service before opening Remote Desktop.

Do not change the restart policy to `unless-stopped` for this test setup:
that policy can relaunch the container after a Windows guest shutdown.

## Persistence and backup

- Codespace `/workspaces` is the persistent location for the repository and
  `windows-test-data`.
- Docker's runtime storage is separate and may be recreated after a Codespace
  stop/resume or rebuild. Recreate the container from the existing Compose
  configuration; do not reinstall Windows if the guest disk is present.
- A backup should be made only while the Windows guest and its container are
  stopped. Verify the backup before considering it usable.
- Keep backups outside the guest-data directory and never commit virtual disks
  or credentials to Git.

## Data safety rules

Never run these commands against the active destination:

- `docker compose down -v`
- `docker system prune --volumes` or `docker system prune -a --volumes`
- `docker volume prune`
- Any command that deletes `windows-test-data/` or `data.img`

Do not use Rebuild or Delete as a troubleshooting shortcut. Rebuilds can
discard files outside the persistent workspace. Keep the source Codespace
available until the destination has an independent verified backup and the
owner explicitly decides to retire it.
