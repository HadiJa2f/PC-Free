# PC-Free lightweight Codespace: setup, operation, and migration

This guide documents the tested lightweight setup on branch `reduce-disk-usage`
and source Codespace `stunning-space-barnacle-qvxx4qvg76v52xpgj`.
The original Codespace `ominous-parakeet-6vpp5gv797r73r6r5` has been deleted.
Its local workspace, original Windows disk, and temporary backup were deleted
with it. The Git repository and its branches remain available.

## Current state and next target

- The lightweight test Codespace is the current working source and contains
  the tested Windows guest disk in `windows-test-data/`.
- The source Codespace uses 2 CPU cores and 8 GB RAM.
- The next planned environment is a **new 4-core / 16-GB Codespace** created
  from branch `reduce-disk-usage`, using the same lightweight devcontainer.
- The 4-core/16-GB machine is a compute upgrade, not a storage upgrade.
  Its disk allocation is still 32 GB in the currently offered machine type;
  verify actual free space after creation. Do not assume that additional RAM
  or CPU cores increase disk capacity.
- Creating the new Codespace does not copy the existing Windows VM. The
  complete `windows-test-data/` directory must be migrated from the current
  test Codespace after the new Codespace is ready.

## What this test proves

The test uses the Ubuntu 24.04 base devcontainer with Docker-in-Docker and SSH
server features. The Windows guest runs in the `dockurr/windows` container
using KVM acceleration. The test was booted, accessed through the web viewer
and RDP, shut down and restarted, and its desktop test file persisted.

## Create the new 4-core Codespace

1. Open [GitHub Codespaces](https://github.com/codespaces).
2. Choose **New codespace** and select repository `HadiJa2f/PC-Free`.
3. Select branch `reduce-disk-usage` (do not select `main` for this
   lightweight environment).
4. In the machine-type selector, choose the available **4 cores / 16 GB RAM /
   32 GB storage** option (previously shown as `standardLinux32gb`). If that
   option is not offered, stop and report the available options; do not choose
   a different type without checking first.
5. Create the Codespace and wait for its setup to finish.
6. In its terminal, verify the environment before migrating any VM data:

   ```bash
   nproc
   free -h
   df -h /workspaces
   docker version
   test -r /dev/kvm && echo "KVM readable"
   test -c /dev/net/tun && echo "TUN available"
   command -v sshd
   ```

7. Confirm that it reports 4 CPU cores, Docker works, KVM/TUN are present,
   SSH server is installed, and sufficient free space is available.

**Do not delete or stop using the current test Codespace yet.** It is the only
remaining location of the working Windows guest disk until migration and
validation on the new 4-core Codespace are complete.

## One-time local requirements

- Windows with Microsoft Remote Desktop (`mstsc.exe`)
- GitHub CLI (`gh`) installed and authenticated to the account that owns
  the Codespace
- Codespaces permission for GitHub CLI. If needed, run:
  `gh auth refresh -s codespace`

## Start Windows and connect

1. Download both `connect/PC-Free-Test-Connect.cmd` and
   `connect/PC-Free-Test-Connect.ps1` from this branch into the same folder
   on your Windows computer.
2. Run `PC-Free-Test-Connect.cmd`. Keep the PowerShell file beside it.
3. The launcher starts the test Codespace if it is stopped.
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
`windows-test.yml`; credentials are held in the local `.env` file.
These local files are intentionally excluded from Git.

## Safe shutdown

1. Shut Windows down from inside the guest using the Windows Start menu.
2. Wait until the guest has completed shutdown.
3. In the Codespace terminal, stop the container:

   ```bash
   docker stop --time 120 pc-free-windows-test
   ```

4. Confirm that the container state is `exited`:

   ```bash
   docker inspect pc-free-windows-test --format '{{.State.Status}}'
   ```

5. Only then stop the Codespace from GitHub.

The container uses `restart: unless-stopped`; therefore, shutting down Windows
inside the guest alone may cause the container to restart it. Explicitly
stopping the container after guest shutdown prevents that restart.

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

## Move the Windows installation to the new 4-core Codespace

A new Codespace does not automatically contain this guest disk. Migration is
possible without reinstalling Windows, provided the complete guest data
directory is copied intact while the source VM is stopped.

Recommended safe sequence:

1. Create and validate the destination 4-core Codespace as described above.
2. In the source test Codespace, shut Windows down cleanly, then stop
   `pc-free-windows-test` and verify its state is `exited`.
3. Make and verify a backup of the complete `windows-test-data/` directory.
   Do not copy only `data.img`: preserve the other VM state files and any
   installation media/state needed by the image.
4. Transfer the directory to the destination Codespace's persistent
   `/workspaces/PC-Free/` area. The transfer method must support large files
   and preserve sparse-file efficiency where possible.
5. Create the destination's private `.env` and `windows-test.yml` files.
   Do not transfer credentials through Git or publish them in the repository.
6. Confirm the destination has enough free disk space before starting the VM.
7. Start the container and verify web viewer, RDP, and important guest files.
8. Keep the source test Codespace intact until the destination has booted
   successfully and the important guest files have been checked.

The transfer can take time because the disk image is large. The 4-core/16-GB
Codespace is a compute upgrade, not a larger disk; check its actual storage
capacity and free space before migration.

## Data safety rules

Never run these commands against the test or destination environment:

- `docker compose down -v`
- `docker system prune --volumes` or `docker system prune -a --volumes`
- `docker volume prune`
- Any command that deletes `windows-test-data/` or `data.img`

Do not use Rebuild or Delete as a troubleshooting shortcut. Rebuilds can
discard files outside the persistent workspace. This launcher, Compose file,
and test disk are separate from the deleted original PC-Free Codespace.
