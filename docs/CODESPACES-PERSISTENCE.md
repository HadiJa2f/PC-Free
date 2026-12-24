# Historical note — Codespaces persistence

This file is retained for historical context only. Its earlier environment-specific measurements and instructions are not the current installation procedure.

**Use [WINDOWS-VM-OPERATIONS.md](WINDOWS-VM-OPERATIONS.md) as the sole operational source of truth for branch `main`.** It covers fresh provisioning, resource compatibility, storage, safe startup/shutdown, migration, launcher behavior and data safety.

Important corrections:
- Do not assume the old 4-vCPU / 16-GB machine profile applies to a newly created Codespace.
- Do not assume a fresh Codespace contains `.env`, `windows-test.yml` or `windows-test-data/`.
- Do not use the historical branch, Codespace name, RAM/CPU values or port assumptions without checking the current host and tracked configuration.
- The guest disk is persistent workspace data, not a Git-tracked file. Never delete or overwrite the only copy.
- A clean checkout is not a migration of Windows.

For current configuration, use `windows-test.example.yml`, `.env.example`, `scripts/start-test.sh` and `scripts/storage-check.sh`, subject to the compatibility checks in the canonical guide.
