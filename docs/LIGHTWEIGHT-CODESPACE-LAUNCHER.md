# One-click launcher for the lightweight Codespace test

This guide applies only to branch `reduce-disk-usage` and Codespace
`stunning-space-barnacle-qvxx4qvg76v52xpgj`. It does not change or start the
original Codespace or its Windows disk.

## One-time local requirements

- Windows with Microsoft Remote Desktop (`mstsc.exe`)
- GitHub CLI (`gh`) installed and authenticated to the account that owns the Codespace
- Codespaces permission for GitHub CLI. If needed, run:
  `gh auth refresh -s codespace`

## Start Windows and connect

1. Download the repository branch `reduce-disk-usage` or open its Codespace.
2. Download both `connect/PC-Free-Test-Connect.cmd` and `connect/PC-Free-Test-Connect.ps1` from this branch into the same folder on your Windows computer.
3. Run `PC-Free-Test-Connect.cmd` (the `.ps1` file must stay beside it).
4. The launcher starts the test Codespace if it is stopped.
5. It runs `scripts/start-test.sh` inside the Codespace. The helper reuses
   `windows-test-data/data.img`; it does not delete or recreate the guest disk.
6. The launcher creates private tunnels for the web viewer (local
   `http://127.0.0.1:8807/`) and RDP (local `127.0.0.1:13389`), then starts
   Microsoft Remote Desktop.

Sign in to the Windows guest as `Free-PC` using the password configured inside
that Windows installation. Keep the launcher/tunnel processes running while
using RDP.

## Stop safely

Shut Windows down from inside the guest first. Then, in the Codespace terminal:

```bash
docker stop --time 120 pc-free-windows-test
```

Only after the container reports `exited`, stop the Codespace from GitHub.
Do not use Rebuild or Delete for this persistence test.

## Data safety

- The Windows guest disk is `windows-test-data/data.img` in the persistent
  `/workspaces` area.
- `.env`, `windows-test.yml`, and `windows-test-data/` are ignored by Git.
- Never run `docker compose down -v`, `docker system prune --volumes`, or
  delete `windows-test-data/`.
- This launcher is separate from the original PC-Free launcher and uses
  different Codespace and port settings.
