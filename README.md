# CodexForge

[![CI](https://github.com/SorbetUP/CodexForge/actions/workflows/ci.yml/badge.svg)](https://github.com/SorbetUP/CodexForge/actions/workflows/ci.yml)

Portable token-efficiency stack for Codex and native agent runtimes used by Zeron.

CodexForge bundles:

- `Headroom` to compress LLM traffic through a local proxy
- `RTK` to compact shell output for Codex, Claude Code, Mistral Vibe, Gemini CLI and Antigravity
- a Codex-native persistent memory layer inspired by `MemStack`
- `Open Computer Use` through a shared on-demand skill and CLI/JavaScript; MCP optional
- optional external `Token Optimizer` for Codex, Claude Code and Antigravity usage audits and session continuity (separate noncommercial license)
- optional offline `Codex → Zeron` conversation migration
- `Causal Trace`, a lightweight debugging and execution-audit skill
- `Mole`, an external disk analysis CLI with an on-demand storage-audit skill (macOS/Linux)

The goal is simple: spend fewer tokens, keep multi-session work usable longer, and make the setup easy to reinstall on a new machine.

## Quick Start

```bash
git clone https://github.com/SorbetUP/CodexForge.git
cd CodexForge
./install.sh
codex-stack-doctor
codex-stack
```

## Try It Now

If you want to test it immediately on your current machine:

```bash
cd /path/to/CodexForge
./install.sh
~/.local/bin/codex-stack-doctor
~/.local/bin/codex-stack --version
```

Expected result:

- `codex-stack-doctor` should show only `[ok]`
- `codex-stack --version` should print the Headroom wrapper banner, then `codex-cli ...`

## GUI App (macOS)

CodexForge can also be used with the Codex desktop app on macOS.

The GUI path works differently from the CLI:

- `AGENTS.md` and `.codex-memory` are already shared through `~/.codex`
- `Headroom` must be injected into the app through the macOS GUI environment
- this requires restarting `Codex.app` after enabling the environment

Enable GUI mode:

```bash
codexforge-gui-enable
```

Restart the app:

```bash
codexforge-gui-restart
```

Verify GUI mode:

```bash
codexforge-gui-doctor
```

Disable GUI mode:

```bash
codexforge-gui-disable
```

## What It Does

- installs `Headroom` into an isolated virtualenv under `~/.codex-stack/venv`
- installs `RTK` if missing
- installs [Open Computer Use](https://github.com/ifuryst/open-computer-use) and installs a local CLI launcher and shared skill (no MCP by default)
- creates a `codex-stack` launcher in `~/.local/bin`
- routes Codex through `Headroom` with `headroom wrap codex --no-rtk`
- configures RTK natively for selected or detected providers
- adds global Codex guidance in `~/.codex/CODEX_STACK.md`
- avoids polluting every project with auto-generated local `AGENTS.md` files
- provides a script to initialize persistent project memory

## Install

```bash
git clone https://github.com/SorbetUP/CodexForge.git
cd CodexForge
./install.sh
```

Then launch Codex with:

```bash
codex-stack
```

## Zeron and native providers

Install or update on the device that actually runs the agents (macOS/Linux):

```bash
CODEXFORGE_PROVIDERS=codex,claude,vibe,gemini,antigravity \
CODEXFORGE_ENABLE_TOKEN_OPTIMIZER=1 ./install.sh
```

Omit the provider list to detect installed executables on PATH. Explicit selection also
configures RTK for Zeron-managed binaries not on PATH. On an existing installation, run
the same environment variables with `bash install-providers.sh` to configure just the
provider integrations. Upgrade RTK first if your installed version lacks one of these
native integrations. Native Windows installation is not supported by this shell stack.

| Native agent runtime | RTK | External Token Optimizer | OCU |
|---|---|---|---|
| Codex | Native hook | Balanced; auto-install on current Codex CLI | CLI skill |
| Claude Code | Native hook | Native plugin; run /token-optimizer once | CLI skill |
| Mistral Vibe | Native pre_tool hook | No dedicated upstream adapter | CLI skill |
| Gemini CLI | Native hook | No dedicated upstream adapter | CLI skill |
| Google Antigravity | Native integration (current RTK) | Beta, opt-in, pinned upstream v5.13.85 | CLI skill |

The table is runtime coverage, not a promise that every model provider in Zeron is a
native harness. For example, a Mistral model running inside a different coding agent
uses that agent's hook system. Zeron's registry agents, sandboxed sessions and
nonstandard config roots need a live smoke test; the installer does not change Zeron's
permissions or inject a proxy into all runtimes. Headroom remains Codex-launcher-only.

For Claude Code, the opt-in installer registers and installs the native plugin; run
`/token-optimizer` once in native Claude Code to review consent and activate hooks.
For recent Codex versions, the opt-in installer registers the marketplace, installs the plugin via `codex plugin add`, and enables the balanced hooks. Older CLIs need the manual steps below. For Antigravity,
the upstream beta installer is invoked from a separate version-pinned checkout.
For Vibe and Gemini CLI only RTK and the shared CLI skill are available.

RTK is the preferred shell compressor. Token Optimizer may also filter shell output
on Claude/Antigravity; to avoid overlapping compression, set
`TOKEN_OPTIMIZER_BASH_COMPRESS=0` in the host agent environment where supported and
verify the native hooks. Do not assume savings are additive. No automatic daemon,
extra MCP, credential forwarding or permission bypass is installed.

## Open Computer Use (CLI-first)

CodexForge installs the pinned npm package `open-computer-use@1.1.6` under
`~/.local/share/codexforge/open-computer-use`, without sudo, and a launcher
`~/.local/bin/codexforge-ocu`. Node.js 18+ and npm are required; Codex is not
required for the CLI. The skill is placed in `~/.agents/skills/codexforge-computer-use/`,
which Zeron's shared skill discovery supports. It is loaded on demand, not as MCP
schemas on each request. Native harness skill discovery and permissions may differ.

```bash
~/.local/bin/codexforge-ocu capabilities --json
~/.local/bin/codexforge-ocu doctor
~/.local/bin/codexforge-ocu call list_apps
~/.local/bin/codexforge-ocu js --file automation.mjs
```

On macOS 14+, grant Accessibility and Screen Recording manually if needed. On
Linux, use the logged-in graphical session with AT-SPI2 / D-Bus. Restart Zeron
and start a new chat. Use `CODEXFORGE_SKIP_OCU=1` on headless machines.

No new MCP registration is made by default. Prior installations are preserved to
avoid deleting user-managed configurations. To remove an old Codex registration
after checking its name with `codex mcp list`:

```bash
codex mcp remove open-computer-use
```

If you previously configured a shared OCU MCP in Zeron, disable it in Settings → MCP.
To deliberately retain the old Codex MCP mode, use `CODEXFORGE_OCU_MCP=1 ./install.sh`.
See [upstream CLI and scripting documentation](https://github.com/ifuryst/open-computer-use/blob/v1.1.6/skills/open-computer-use/references/usage.md).
The native JS implementation still uses its internal transport, but no model-facing
MCP tool schema is required. Uninstall removes the CodexForge launcher and managed
skill, leaving the separately installed runtime and any existing MCP registrations intact.

## Optional Token Optimizer (personal use)

[Token Optimizer](https://github.com/alexgreensh/token-optimizer) is a separately installed third-party plugin. Its [PolyForm Noncommercial license](https://github.com/alexgreensh/token-optimizer/blob/main/LICENSE) and [small business permission](https://github.com/alexgreensh/token-optimizer/blob/main/LICENSE-SMALL-BUSINESS.md) apply independently of CodexForge. No upstream code is bundled; review the license before enabling it. Marketplace updates are managed by Codex, not pinned by CodexForge.

Register the marketplaces for detected or explicitly selected supported providers during installation:

```bash
CODEXFORGE_ENABLE_TOKEN_OPTIMIZER=1 ./install.sh
```

If the installer reports an older Codex CLI, or after a normal installation without opt-in, run `codexforge-token-optimizer register`. In Codex, open `/plugins` and install Token Optimizer. Then explicitly enable the hooks:

```bash
codexforge-token-optimizer enable
```

Restart Codex and review/trust the hooks if prompted. The helper selects the newest installed numeric-version plugin and requests the upstream **balanced** profile, not aggressive Bash rewriting. Headroom and RTK remain responsible for their existing compression layers. Python 3.9+ is required. Token Optimizer reads local session logs and can retain source snippets and checkpoints; consult its [privacy policy](https://github.com/alexgreensh/token-optimizer/blob/main/PRIVACY.md). No dashboard server is started by CodexForge.

```bash
codexforge-token-optimizer doctor
codexforge-token-optimizer report
codexforge-token-optimizer dashboard
```

Finish one Codex turn before checking hook execution. Reported API-equivalent savings are not subscription quota guarantees. To remove the hooks, run `codexforge-token-optimizer disable` before uninstalling CodexForge. Remove the external plugin separately via `/plugins` if desired; session data is retained. The normal CodexForge uninstall removes only its helper, not external plugins or their hooks. For other native providers, follow upstream uninstall instructions. Remove their RTK integration with the corresponding `rtk init ... --uninstall` command if desired.

## Import Codex chats into Zeron (optional)

Migrate local Codex conversations, titles, projects, archived chats, reasoning and tool history into the local Zeron profile (v0.3.21). Close Codex and Zeron, including the Zeron daemon. Run a dry run before applying:

```bash
./import-codex-to-zeron.sh
./import-codex-to-zeron.sh --apply
```

The standalone Python importer creates a private backup and uses bounded, transactional batches. No Rust build, Frieren or account connection required. See the [migration guide](tools/codex-to-zeron/README.md) for limitations, custom paths and recovery. No migration runs during normal CodexForge installation.

## Causal Trace skill

A short, model-agnostic investigation workflow: follow an action from its actual entry point to its outcome, inspect state transitions and contracts, identify the first divergence, and validate findings. Useful for crashes, missing behavior, slow paths and feature audits. It does not force a report format, exhaustive call-tree traversal, or code edits.

Installed by `./install.sh` into `~/.agents/skills/causal-trace/SKILL.md`, or independently with `bash install-causal-trace.sh`. Existing custom skills are preserved. In a new Codex session, invoke it explicitly:

```text
$causal-trace Trace the click on the Save button through to persistence. Find any bugs or unnecessary work.
```

Codex may also select it automatically when relevant. See [the complete skill](skills/causal-trace/SKILL.md). Its effectiveness on smaller models is a hypothesis to evaluate, not a measured benchmark result.

## Mole and storage audit (macOS / Linux)

CodexForge installs the official [Mole CLI](https://github.com/tw93/Mole), as a separate
GPL-3.0 tool, and a shared [storage-audit skill](skills/storage-audit/SKILL.md).
No MCP, automatic cleanup, background scan, or sudo is requested by CodexForge.
A working existing Mole installation is preserved. New installs select the upstream
release by OS and verify the downloaded installer against its pinned Git blob hash:

| OS | Release | Support |
|---|---|---|
| macOS | [1.75.0](https://github.com/tw93/Mole/releases/tag/V1.75.0) | Native macOS CLI; macOS 12+ |
| Linux | [0.8.0](https://github.com/tw93/Mole/releases/tag/V0.8.0-linux) | Early native Linux release; Arch/Omarchy and Debian/Ubuntu package support; Fedora user-level features only, RPM/DNF checks separate |
| Bazzite | Same Linux release + CodexForge Bazzite audit profile | User-space Mole, Atomic/Steam/Flatpak/container inventory; no native Mole system-maintenance port |

Install with the normal `./install.sh`, or independently with `bash install-mole.sh`.
The upstream installer uses the user-level bin directory on both platforms. To skip,
set `CODEXFORGE_SKIP_MOLE=1`. Existing user-edited skills are preserved. Uninstalling
CodexForge removes only its unchanged storage-audit skill; Mole stays installed.

```bash
mo --version
mo analyze --json "$HOME"
mo clean --dry-run
mo purge --dry-run
mo uninstall --list
```

If `mo` is not on PATH after installation, use `~/.local/bin/mo`. Restart Zeron
and use the shared skill from a new session (Codex, Claude or another compatible
local agent). Ask for a disk audit with path, size, purpose, provenance, usage,
rebuild cost, risk and proposed action. Require evidence before recommending removal,
account for hardlinks/snapshots and report partial scans. The skill is guidance, not
a security sandbox. No actual deletion is part of installation or audit. WSL guest
space and host virtual disk space differ; native Windows Mole is not integrated here.
Update existing Mole separately with its upstream package manager or CLI.

### Bazzite / Fedora Atomic

Run `bash install-mole.sh` on the **host**, not in Distrobox. Installation stays
in the user home and does not layer RPMs or alter the image. Bazzite is detected
from os-release ID/VARIANT_ID/IMAGE_ID. The shared skill includes a bounded,
read-only inventory script:

```bash
bash ~/.agents/skills/storage-audit/scripts/bazzite-audit.sh
# Optional targeted disk measurements (may take longer):
bash ~/.agents/skills/storage-audit/scripts/bazzite-audit.sh --sizes
```

It inventories bootc/rpm-ostree deployments, Flatpak, rootless Podman/Distrobox,
journal usage, Steam data paths, Waydroid and VM storage, and displays the official
`ujust --show clean-system` recipe without running it. Missing commands, access
failures and timeouts are reported. External Steam libraries and rootful containers
need separate investigation. Preserve rollback images, saves/Proton prefixes and
persistent volumes; do not use host DNF or direct system-file deletion. See the
[official Bazzite maintenance documentation](https://docs.bazzite.gg/Installing_and_Managing_Software/ujust/).
This is a CodexForge profile around upstream Mole, not a fork of Mole.

## Verify

```bash
codex-stack-doctor
```

You can also check that Codex launches through Headroom:

```bash
codex-stack --version
```

## Project Memory

In any project:

```bash
./init-project-memory.sh /path/to/project
```

The script creates:

- `.codex-memory/PROJECT.md`
- `.codex-memory/DECISIONS.md`
- `.codex-memory/TASKS.md`
- `.codex-memory/SESSION.md`
- `AGENTS.md` with compact rules that push Codex to reuse memory instead of re-reading the whole repository

## Uninstall

```bash
./uninstall.sh
```

## Notes

- `MemStack` is designed for Claude Code. CodexForge adapts the same useful idea, persistent compact memory, using files and conventions that Codex can read directly.
- `Headroom` does not permanently rewrite your whole shell environment. `OPENAI_BASE_URL` is injected by `codex-stack`.
- `RTK` remains globally installed because that is how it integrates with Codex.
- For the macOS desktop app, `OPENAI_BASE_URL` is injected with `launchctl setenv`, then applied after restarting `Codex.app`.
- Sources: [Headroom](https://github.com/chopratejas/headroom), [RTK](https://github.com/rtk-ai/rtk), [MemStack](https://github.com/cwinvestments/memstack), [Open Computer Use](https://github.com/ifuryst/open-computer-use)
