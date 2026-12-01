# GitHub Codespaces: Windows persistence and recovery

This guide documents the setup that was tested successfully in the PC-Free Codespace on 1 December 2026.

## Tested configuration

- GitHub Codespaces machine: 2 vCPU, 8 GB RAM, 32 GB workspace storage.
- Windows container image: \`dockurr/windows\`.
- Windows guest allocation: 3 GB RAM and 2 CPU cores.
- Compose bind mount: \`./windows-data:/storage\`.
- Windows virtual disk: \`windows-data/data.img\` (64 GB virtual capacity; about 12 GB allocated at test time).
- Docker data root: \`/tmp/docker-data\`.
- Remote access: Codespaces forwarded port 3389 (RDP); port 8006 is the web/noVNC interface.

The exact tested Compose and environment templates are \`windows10.example.yml\` and \`.env.example\`. Copy them to \`windows10.yml\` and \`.env\` respectively, then set private credentials in \`.env\`. The helper scripts in \`scripts/\` provide guarded startup, confirmed container stop, and read-only diagnostics.

## Control panel and one-click RDP

The repository includes a private web control panel. The Codespaces lifecycle hook in \`.devcontainer/devcontainer.json\` runs \`bash scripts/panel-start.sh\` after the Codespace starts and requests automatic forwarding of port 8787. Open that port from the Ports tab and keep its visibility set to **Private**.

The panel is protected by a random 256-bit token in the ignored workspace file \`.pc-free-panel-token\`. The startup command prints the token; run \`bash scripts/panel-start.sh\` again if you need to display it. Enter it in the panel. Do not commit or share it.

Use the panel's Start button to start a stopped Windows container or detect an already-running one. The panel reports RDP readiness separately from the Docker container state. The Start helper is idempotent and does not recreate or erase an existing running guest.

### Daily connection with one click

The local launcher in \`connect/\` handles the normal connection workflow.

One-time setup on the local Windows computer:

1. Install GitHub CLI (for example, with \`winget install --id GitHub.cli\`).
2. Run \`gh auth login\` and sign in to the GitHub account that owns this Codespace.
3. Grant the Codespaces lifecycle scope once with \`gh auth refresh -s codespace\`.
4. Download **both** \`PC-Free-Connect.cmd\` and \`PC-Free-Connect.ps1\` from the repository's \`connect/\` folder into the same local folder.
5. Create a desktop shortcut to \`PC-Free-Connect.cmd\`.

For normal use, double-click that desktop shortcut. The launcher checks the Codespace, starts it if shut down, waits until it is available, and runs \`bash scripts/start.sh\` remotely to start Windows from the existing workspace disk. It then creates a private local tunnel for the web viewer (local port 8806), opens the viewer in the browser, and waits for the Windows guest's RDP service to respond before creating the RDP tunnel (local port 3391) and opening Microsoft Remote Desktop.

The browser viewer is opened automatically as part of the one-click sequence; there is no need to select the forwarded port manually. Keep the launcher window and the GitHub CLI tunnel processes running while using RDP. If the launcher times out, inspect the web viewer before retrying; it shows the guest's actual boot screen.

The launcher does not delete or format the Windows disk. On the first Remote Desktop login, Windows may ask for the guest credentials and show its certificate confirmation; save the credentials in Windows Credential Manager if desired. These first-use security prompts cannot safely be bypassed by the launcher.

If the launcher reports an authentication-scope error, run \`gh auth refresh -s codespace\` once and retry. The web control panel remains available for status checks and manual administration, but it is no longer part of the normal connection path.

To stop Windows, first shut down the guest from its own Start menu. Only then use the panel's Stop button and confirm the shutdown. The panel intentionally does not force-stop a guest that has not been shut down cleanly.

**Important:** The first adoption of the new \`.devcontainer/devcontainer.json\` may require a Codespaces rebuild. Do not rebuild while Windows is running. First shut down Windows gracefully, confirm that \`windows-data/data.img\` remains in the workspace, and then use the Codespaces rebuild action. The Windows disk is stored under \`/workspaces\` and must not be deleted.

## Important storage distinction

There are two different kinds of storage:

1. **Persistent Windows data:** \`/workspaces/PC-Free/windows-data\` is inside the Codespaces workspace. The Windows disk and its companion state files must remain here.
2. **Disposable Docker runtime:** in the tested setup, Docker's data root is \`/tmp/docker-data\`. Codespaces may clear \`/tmp\` when the Codespace is stopped. Docker images, containers, and named volumes stored there must therefore be treated as disposable and recreated when necessary.

Do not move the Windows disk into \`/tmp\`. Do not replace the bind mount with a new empty named volume.

## First-time setup

1. Create a Codespace for this repository.
2. Create the private environment file and Compose file:

   \`\`\`bash
   cp .env.example .env
   cp windows10.example.yml windows10.yml
   chmod 600 .env
   \`\`\`

3. Edit \`.env\` and set your Windows username and password. Never commit \`.env\`.
4. Confirm the persistent workspace path has enough free space:

   \`\`\`bash
   df -h /workspaces
   \`\`\`

5. Ensure Docker is configured as intended, then check its data root:

   \`\`\`bash
   docker info --format 'DockerRootDir={{.DockerRootDir}}'
   \`\`\`

6. Start Windows:

   \`\`\`bash
   bash scripts/start.sh

   # Or use Docker Compose directly:
   # docker compose -f windows10.yml up -d
   # docker logs windows --tail=50
   \`\`\`

Wait for \`Windows started successfully\` before connecting.

## Normal start after a Codespace stop/start

After the Codespace has resumed, Docker may have no containers or images because its data root was under \`/tmp\`. This is expected in the tested configuration and does **not** mean the Windows installation was erased.

1. Confirm the Windows disk still exists:

   \`\`\`bash
   ls -lh /workspaces/PC-Free/windows-data/data.img
   \`\`\`

2. Confirm \`windows10.yml\` and \`.env\` exist. These are local configuration files and may be excluded from Git.
3. Recreate the container using the existing disk:

   \`\`\`bash
   bash scripts/start.sh

   # Or use Docker Compose directly:
   # docker compose -f windows10.yml up -d
   # docker logs windows --tail=50
   \`\`\`

Docker may need to download the \`dockurr/windows\` image again. This is not a Windows reinstall: Compose mounts the existing \`windows-data\` directory at \`/storage\`.

4. Wait for \`Windows started successfully\`, then connect. For RDP from Windows PowerShell, create a local tunnel (replace the placeholder with your Codespace name):

   \`\`\`powershell
   gh codespace ports forward 3389:3391 -c YOUR_CODESPACE_NAME
   \`\`\`

   Keep that terminal open. In a second PowerShell window, run:

   \`\`\`powershell
   mstsc /v:127.0.0.1:3391
   \`\`\`

   Alternatively, open port 8006 from the Codespaces Ports tab for the web/noVNC interface.

## Graceful shutdown before stopping a Codespace

1. Shut Windows down from inside the Windows Start menu (Power → Shut down).
2. In the Codespace terminal, verify the container state:

   \`\`\`bash
   docker inspect windows --format 'Status={{.State.Status}}'
   \`\`\`

3. If the container is still running after Windows has shut down, confirm that fact and stop it:

   \`\`\`bash
   bash scripts/stop.sh --windows-shutdown-confirmed
   \`\`\`

   The script only stops the Docker container; it does not send a Windows shutdown request. Do not run it until Windows has been shut down inside the guest.

4. Verify it reports \`Status=exited\`.
5. Stop the Codespace from the GitHub Codespaces page. Do not delete the Codespace.

## Critical safety rules

- **Never run** \`docker compose down -v\`, \`docker volume rm\`, or commands that delete \`windows-data\` unless you intentionally want to erase the Windows installation.
- Never commit \`.env\`, Windows disk images, or the \`windows-data/\` directory.
- Do not assume Docker containers or images survive a Codespace stop when Docker's data root is under \`/tmp\`.
- Keep the bind mount \`./windows-data:/storage\`; it is the persistence mechanism.
- Before any storage cleanup, inspect the target carefully. Do not use broad prune/delete commands as a substitute for understanding which filesystem contains the data.
- The guest's virtual disk capacity (64 GB) is not the same as the actual space currently allocated on the host filesystem.

## Recovery verified on 1 December 2026

The following full cycle was completed successfully:

1. Windows was shut down and the container stopped.
2. The Codespace was stopped and resumed.
3. Docker had no containers, images, or named volumes after resume; its root was still \`/tmp/docker-data\`.
4. The workspace still contained \`windows-data/data.img\` and the companion files.
5. The Compose project recreated the container with \`./windows-data:/storage\`.
6. Logs reported \`Windows started successfully\`.
7. RDP connected and the previous desktop, installed applications, and a desktop test file were all present.

This confirms persistence across the tested Codespace stop/resume cycle for this configuration. It does not replace an independent backup.
