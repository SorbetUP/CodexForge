# Import Codex conversations into Zeron

Optional standalone migration tool for Zeron v0.3.21. No Frieren, Cube, Rust compiler, CodexForge stack installation, or account connection is needed. The importer targets the **local** Zeron profile only.

## Quick start

1. Install Zeron and open its local profile once. Close Zeron **and its daemon**. Close Codex so the source does not change, or point the importer at an already prepared, consistent snapshot.
2. Install Python 3.10+ (with venv and pip) on macOS or Linux.
3. From the CodexForge checkout:

```bash
./import-codex-to-zeron.sh
./import-codex-to-zeron.sh --apply
```

The first command only previews the migration; the second explicitly writes the local Zeron database. The launcher installs prebuilt Python dependencies into an isolated environment under `~/.codex-stack/zeron-import-venv` if needed. No sudo or Rust compilation. Dependency installation may need network access; the migration itself is offline.

Defaults: `$CODEX_HOME` or `~/.codex`, `$ZERON_DATA_DIR` or `~/.zeron`. Override the locations or batch size:

```bash
./import-codex-to-zeron.sh --codex-home /path/to/codex --zeron-home /path/to/zeron --batch-size 50 --apply
```

## What it imports

- Chats, renamed titles, dates, archived flags, project roots and available working directories.
- User/assistant messages, recorded reasoning summaries and commentary, supported tool calls and outputs.
- Parent/child subagent references when identifiable, and native Loro snapshots with a Zeron registry.
- JSONL and Zstandard-compressed JSONL histories, plus available catalog metadata.

It preserves source files without re-executing historical commands. Duplicate rollouts are resolved using the richer transcript; all original rollouts are backed up. Catalog-only entries cannot reconstruct missing messages. Images and unmapped events are retained in the raw local backup rather than fully converted into the UI. Resume of the original Codex session, cross-device sync, arbitrary future Zeron versions, and Windows writes are not guaranteed.

## Safety and recovery

- Dry run is the default. Keep both applications closed during apply. The engine lock is checked per batch; do not reopen Zeron between batches.
- A single pre-import SQLite backup plus copies of discovered rollouts is made under `ZERON_DATA_DIR/codex-import-backups/` (or `~/.zeron/codex-import-backups/`). Allow sufficient free disk space. Backups and temporary plans may contain **private chats, filenames, tool outputs and sensitive information**. Do not share or commit them. The importer does not copy Codex auth.json.
- Batches of 100 by default run in separate processes to bound memory; each transaction is atomic, but the entire multi-batch run is not. Interrupted batches roll back; earlier committed batches remain. Rerunning skips existing deterministic chat IDs, not updates to them. Use a smaller batch for limited memory. A single huge rollout can still need substantial RAM.
- The importer refuses unsupported registry schemas and nonlocal registry state. It writes the local database directly; do not use on a synced profile. Reopening or switching profiles may have other Zeron sync behavior.
- To restore the original state, stop Zeron and its daemon, keep a separate copy of the current database, and restore the pre-import SQLite backup using SQLite's backup API. Do not blindly replace a live database or reuse stale WAL/SHM files.
- No logs, real session data, plans, credentials, or machine-specific repair scripts are part of this repository.

## Tests

```bash
cd tools/codex-to-zeron
python3 -m venv .venv
.venv/bin/python -m pip install --only-binary=:all: -r requirements.txt
.venv/bin/python -m unittest -v test_import
```

The fixtures are synthetic. CI requires the real Loro library and checks round-trip serialization, registry deltas, parser behavior, batch boundaries, idempotence, rollback and locking. This is not a full end-to-end graphical Zeron test.
