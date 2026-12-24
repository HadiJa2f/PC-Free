# PC-Free Windows test VM — operational source of truth

**Status: environment-specific; Windows is NOT installed in every Codespace.** This document is the single operational reference for branch `main`. Do not infer that a fresh Codespace contains the guest disk or credentials.

## 1. Repository and branch

- Canonical repository: `HadiJa2f/PC-Free`
- Canonical branch: `main`
- Dev container: Ubuntu 24.04 base image, Docker-in-Docker and SSH features.
- Tracked, safe templates: `windows-test.example.yml`, `.env.example`.
- Local-only runtime files: `windows-test.yml`, `.env`, `windows-test-data/`. These are intentionally not committed.

Always verify before operating:
```bash
git branch --show-current
git remote get-url origin
git status --short
```
Expected branch is `main`; remote should identify `HadiJa2f/PC-Free`. Do not run a startup script from another branch or repository.

## 2. Important distinction: host vs guest

A Codespace is the Ubuntu host. Windows runs inside the Docker container `pc-free-windows-test` using `dockurr/windows`. The Windows virtual disk is a file in the persistent workspace; it is not part of the Git repository.

A new Codespace starts without the old Codespace's local `.env`, `windows-test.yml`, or `windows-test-data/` unless they are explicitly provisioned or copied. A clean checkout is NOT a Windows migration.

## 3. Verified fresh Codespace snapshot (24 Dec 2026)

The newly created Codespace inspected during this session reported:

| Property | Observed value |
|---|---|
| OS | Ubuntu 24.04.3 LTS |
| Branch | `main` |
| Remote | `https://github.com/HadiJa2f/PC-Free` |
| vCPU | 2 |
| RAM | 7.8 GiB total; about 5.8 GiB available at inspection |
| `/workspaces` | 32 GB total; 29 GB free at inspection |
| `/tmp` | 44 GB total; 38 GB free at inspection |
| Docker Compose | v2.40.3 |
| KVM | `/dev/kvm` present |
| Windows data directory | absent |
| local `.env` | absent |
| local `windows-test.yml` | absent |

The user selected West Europe when creating this Codespace, but the region was not independently verified by the shell output available at the time. Do not record a precise Azure region/location as verified until Codespaces metadata confirms it.

These are a point-in-time measurements, not permanent resource guarantees. Re-run:
```bash
nproc
free -h
df -h /workspaces /tmp
docker compose version
test -e /dev/kvm && ls -l /dev/kvm
```

## 4. Compose template and resource compatibility

The tracked `windows-test.example.yml` currently specifies:
- Windows 10 guest
- `RAM_SIZE: "10G"`
- `CPU_CORES: "4"`
- `DISK_SIZE: "64G"` (virtual capacity, NOT host storage allocated)
- optional scratch disk `DISK2_SIZE: "40G"` at `/tmp/windows-test-scratch`
- web viewer: container 8006 published as Codespace port 18006
- RDP: container 3389 published as Codespace port 13389
- restart policy `no`
- persistent guest data mounted from `./windows-test-data:/storage`

**Do not use this template unchanged on the newly inspected 2-vCPU / 7.8-GiB Codespace.** Its 10-GB guest RAM and 4 guest CPUs exceed the host resources. First choose a supported machine size or explicitly revise guest resource allocations and test stability. Never imply that 10G/4-core guest settings are validated on a 2-vCPU/8-GB host.

The 64-GB virtual disk is only a guest-visible upper capacity. Physical usage is constrained by `/workspaces`. Keep at least 8 GB free; stop large downloads/updates if free space approaches 5 GB. Do not expand the virtual disk to solve a host-space problem.

## 5. First-time provisioning on an EMPTY Codespace

Only do this when intentionally creating a NEW Windows installation. If the goal is to preserve the existing Windows installation, STOP and follow section 8 (migration); do not initialize a fresh guest.

1. Confirm repository, branch and working tree (section 1).
2. Inspect available resources (section 3) and select compatible guest RAM/CPU values. Do not blindly use the template's 10G/4-core allocation on a smaller host.
3. Create local Compose config and credentials:
   ```bash
   cp windows-test.example.yml windows-test.yml
   cp .env.example .env
   chmod 600 .env
   nano .env
   ```
   Set `WINDOWS_USERNAME` and a strong `WINDOWS_PASSWORD`; do not leave example placeholders. Keep `.env` private and never paste its contents into chat or commit it.
4. Review the Compose configuration without starting it:
   ```bash
   docker compose --env-file .env -f windows-test.yml config --quiet
   ```
5. Ensure the Windows data path is genuinely empty/new and that no prior disk is being overwritten. Then start:
   ```bash
   bash scripts/start-test.sh
   ```
6. Wait for the script to report Windows startup and RDP readiness. Access Codespaces forwarded port 13389 for RDP and 18006 for the web viewer; keep both private.
7. Verify Windows boots and test RDP before installing applications or adding personal data.

## 6. Storage model and size reduction

| Path | Persistence / purpose |
|---|---|
| `/workspaces/PC-Free/windows-test-data/` | Persistent Windows system disk and essential guest state. Treat as irreplaceable until a verified backup exists. |
| `/var/lib/docker` | Docker images/container runtime. Separate from guest disk; may need recreation after rebuild. |
| `/tmp/windows-test-scratch` | Optional disposable scratch disk, if configured. `/tmp` may be cleared; never store the only copy of important files here. |

The optional scratch disk is configured in the example Compose file as 40G virtual capacity and mapped to `/storage2`; its host backing directory is under `/tmp`. It is not a backup. Only use it for downloads, caches and reproducible temporary data.

Run the read-only storage report:
```bash
bash scripts/storage-check.sh
```
It warns below 8 GB free on `/workspaces`. For manual inspection:
```bash
df -h /workspaces /tmp
sudo ls -lhs windows-test-data/
docker info --format 'DockerRootDir={{.DockerRootDir}}'
```

Inside Windows, keep downloads and caches on the disposable scratch volume where appropriate. Safe cleanup previously documented includes component cleanup, disabling hibernation if not needed, removing obsolete update downloads/Windows.old, and moving recreatable caches. Reclaiming guest free space on a sparse image requires TRIM to reach the host. Do not run `sdelete -z`; it can inflate the sparse image. Check actual host allocation before/after.

## 7. Start, stop and restart

Do not assume that a launcher in the repository targets the active Codespace. The tracked
launcher currently hard-codes a historical Codespace name; see section 9. Do not run that
tracked launcher until its target has been reviewed and corrected. The separately maintained
local launcher on the user's Windows computer is a different file pair and must be checked
independently.

After confirming the correct destination and local configuration, the manual test-VM startup
helper is `bash scripts/start-test.sh`. It:
- validates `.env`, `windows-test.yml`, Docker and KVM;
- leaves an already-running container untouched;
- reuses `windows-test-data/data.img` when present;
- does not delete or recreate guest disk files;
- if no guest disk exists, may begin a fresh Windows installation;
- waits for Windows boot and RDP port 13389.

Only invoke it after confirming whether the intended operation is a new installation or a
migration of the existing Windows disk.
For manual shutdown, use Windows Start → Power → Shut down. Then verify:
```bash
docker inspect pc-free-windows-test --format 'Status={{.State.Status}} | RestartPolicy={{.HostConfig.RestartPolicy.Name}}'
```
Expected: `Status=exited | RestartPolicy=no`. The `no` restart policy is intentional: do not change it to `unless-stopped`, which can relaunch the VM after guest shutdown.

## 8. Migration to another Codespace (preserve the existing Windows)

A migration is a disk copy, not a Windows reinstall.

1. Shut Windows down cleanly and verify the source container is exited.
2. Keep the source Codespace and source disk untouched until destination validation and a separate backup are complete.
3. Prepare the destination host and confirm sufficient persistent workspace capacity. The destination must have Docker, KVM and a compatible Compose configuration.
4. Transfer the entire `windows-test-data/` directory, preserving sparse-file allocation where possible. Do not copy a live, mounted guest disk.
5. Provision destination-local `.env` securely and create a destination `windows-test.yml` whose guest resources fit that host. Never copy secrets into Git.
6. Compare source and destination file sizes and SHA-256 checksums while the guest is stopped. A checksum match validates file integrity, not Windows bootability.
7. Start destination only after checks pass; validate boot, desktop, existing files/apps, web viewer and RDP.
8. Keep source unchanged until destination has been used successfully and an independent backup exists.

Do not attempt server-to-server copy by piping binary data through a PowerShell text pipeline; text encoding can corrupt a multi-gigabyte disk. Use a binary-safe transfer method and verify checksums.

## 9. Windows client launcher

The tracked launcher pair in this repository is:
- `connect/PC-Free-Test-Connect.cmd`
- `connect/PC-Free-Test-Connect.ps1`

**The tracked PowerShell launcher is not current-ready:** it hard-codes the historical
Codespace name `effective-robot-96xx596475vg37w4q`. Do not run it for the new destination
`cautious-palm-tree-xr4x64x5rpgpcpjgp` until the launcher is deliberately updated and reviewed.

The user also has a separately maintained local pair named `PC-Free-Connect.cmd` and
`PC-Free-Connect.ps1`. Those files are not tracked here and are not interchangeable with
`PC-Free-Test-Connect.*`. Previous local testing reportedly used web local port 8807 and
RDP local port 13389, but verify the actual local launcher before relying on those values.

Any launcher used must:
- target the intended Codespace and repository;
- update only the intended branch with a fast-forward-only operation;
- invoke `scripts/start-test.sh` only after local configuration and disk state are checked;
- preserve private port forwarding and wait for actual RDP readiness;
- never delete, replace, or initialize over an existing guest disk.

The launcher uses GitHub CLI authentication and Codespaces access; it does not need to
contain the Windows guest password. Keep credentials in the destination-local `.env`.

Known intended mappings from the current Compose template:
- Codespaces port 18006 → container web viewer port 8006
- Codespaces port 13389 → container RDP port 3389
- The Windows client may map the local forwarded web port differently; follow the launcher code, not an old hard-coded URL.

## 10. Backup and destructive-operation rules

A verified independent backup is mandatory before deleting/rebuilding a Codespace, changing storage layout, or performing risky disk operations. A scratch disk is not a backup. Keep the backup outside the active guest directory and preferably outside the same Codespace/failure domain.

Never run:
- `docker compose down -v`
- `docker system prune --volumes` or `docker system prune -a --volumes`
- `docker volume prune`
- commands that remove, truncate, overwrite, format or move the only `windows-test-data/data.img`
- Rebuild/Delete on the only Codespace holding the only Windows disk

Never commit `.env`, credentials, Windows disk images or private runtime files.

## 11. Known unresolved items (do not guess)

- The newly inspected West Europe Codespace currently has no Windows disk, `.env` or local Compose file.
- Its exact region has not yet been confirmed from Codespaces metadata.
- Its 2-vCPU / 7.8-GiB host cannot run the template's 10G RAM / 4-CPU guest configuration unchanged.
- The independent backup status of the original Windows disk must be checked before migration or destructive maintenance.
- The locally used launcher variant and its exact local web-forward port must be compared with the tracked `connect/` version before changing launcher behavior.
