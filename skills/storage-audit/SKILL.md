---
name: storage-audit
description: Diagnose disk usage, identify file provenance and purpose, plan safe cleanup or deduplication on macOS and Linux using Mole and targeted native commands. Use for low disk space, unexplained large directories, caches, build artifacts and orphaned data.
---

# Storage audit

Use the existing Mole CLI (`mo`, `~/.local/bin/mo`, or `mole`). No MCP is needed.
Start with `df -h` and `mo analyze --json "$HOME"`; drill down only into large
relevant directories. Inspect scan status and report inaccessible/partial areas.
Use `mo clean --dry-run`, `mo purge --dry-run`, `mo uninstall --list`, and
`mo history --json` as needed. Never run actual cleanup, purge, uninstall, sudo,
or filesystem mutations automatically. Show the plan and let the user execute
or explicitly approve the exact targets and operation; revalidate before acting.
Do not treat a dry-run candidate or file age as proof of disposability.

For each major item give path, measured size, owning application/project,
purpose, evidence, whether currently used, recoverability/rebuild cost, risk,
and a proposed action (keep, clean, move, deduplicate, archive, investigate).
Use project manifests, git status/worktree metadata, package ownership and
process checks selectively. Protect uncommitted changes, sessions/memory,
credentials, user data, datasets, model weights, and unknown files. Distinguish
logical size from allocated/reclaimable bytes, hardlinks, shared extents,
snapshots and mount boundaries; do not sum overlapping paths.

macOS: account for APFS snapshots, Xcode, app containers and access limits.
Linux: account for distro/package manager, mounts, Btrfs, Flatpak, containers,
open-deleted files and systemd journals. Mole's Linux package-manager support
is strongest on Arch and Debian/Ubuntu; on Fedora inspect RPM/DNF separately
with read-only commands. Do not equate WSL guest usage to host VHDX size.

Bazzite / Fedora Atomic: detect Bazzite via ID, VARIANT_ID or IMAGE_ID in
`/etc/os-release`. Run `bash "$HOME/.agents/skills/storage-audit/scripts/bazzite-audit.sh"`
on the host, optionally with `--sizes` for targeted, timed directory measurements.
Use Mole for user-space analysis, not system deployment maintenance. Preserve the
booted and rollback images and pinned deployments; never delete OSTree or bootc
files by hand. Distinguish Flatpak runtimes from `~/.var/app` user data; rootless
and rootful Podman stores; images from persistent volumes; Steam games from shader
caches, Proton prefixes (`compatdata`, may contain saves), Workshop and downloads.
Inspect external Steam libraries via libraryfolders.vdf. Protect Waydroid and VM
images. Read `ujust --show clean-system` to inspect the official recipe, but never
invoke `ujust clean-system`, prune volumes, or remove deployments automatically.
Do not use host DNF cleanup on Bazzite; do not install layered packages for this audit.

Return a compact prioritized report with evidence, uncertainties and estimated
reclaimable space; prefer reuse or relocation over deletion when rebuilding
would be expensive. Never send private file contents or full inventories to
external services. Do not claim recovered space until measured after a change.
