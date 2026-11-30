# CodexForge

[![CI](https://github.com/SorbetUP/CodexForge/actions/workflows/ci.yml/badge.svg)](https://github.com/SorbetUP/CodexForge/actions/workflows/ci.yml)

Portable token-efficiency stack for Codex.

CodexForge bundles:

- `Headroom` to compress LLM traffic through a local proxy
- `RTK` to compact shell output before it reaches Codex
- a Codex-native persistent memory layer inspired by `MemStack`
- `Open Computer Use` to control desktop applications through a local MCP server
- optional external `Token Optimizer` for Codex usage audits and session continuity (separate noncommercial license)
- optional offline `Codex → Zeron` conversation migration
- `Causal Trace`, a lightweight debugging and execution-audit skill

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
- installs [Open Computer Use](https://github.com/ifuryst/open-computer-use) and registers its local MCP server with Codex
- creates a `codex-stack` launcher in `~/.local/bin`
- routes Codex through `Headroom` with `headroom wrap codex --no-rtk`
- configures `RTK` globally for Codex via `rtk init -g --codex`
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

## Open Computer Use

The default installation also installs the pinned npm package `open-computer-use@1.1.6` under `~/.local/share/codexforge/open-computer-use`, without sudo. It requires Node.js 18+, npm and the Codex CLI. The MCP registration uses an absolute Node executable and launcher path so it does not depend on the desktop app's shell PATH. An existing MCP server named `open-computer-use` or `open_computer_use` is left untouched.

```bash
codex mcp list
~/.local/share/codexforge/open-computer-use/node_modules/.bin/open-computer-use --version
```

On macOS 14+, run the following and explicitly grant Accessibility and Screen Recording if prompted. On Linux, use a logged-in graphical session with AT-SPI2 / D-Bus. Restart Codex after registration. No permission grants, locked-use setup or background desktop access are enabled by CodexForge.

```bash
~/.local/share/codexforge/open-computer-use/node_modules/.bin/open-computer-use doctor
```

To skip this optional component (for example on a headless server):

```bash
CODEXFORGE_SKIP_OCU=1 ./install.sh
```

For the upstream optional agent skill and Codex App plugin, see the [Open Computer Use documentation](https://github.com/ifuryst/open-computer-use/tree/v1.1.6). CodexForge installs the stdio MCP server, not the App-specific plugin. Uninstalling CodexForge leaves the separately installed OCU runtime and MCP entry intact, just as RTK remains installed. To remove an OCU registration you no longer use, run `codex mcp remove open-computer-use` (or its actual name), then remove the dedicated installation directory if no other client uses it.

## Optional Token Optimizer (personal use)

[Token Optimizer](https://github.com/alexgreensh/token-optimizer) is a separately installed third-party plugin. Its [PolyForm Noncommercial license](https://github.com/alexgreensh/token-optimizer/blob/main/LICENSE) and [small business permission](https://github.com/alexgreensh/token-optimizer/blob/main/LICENSE-SMALL-BUSINESS.md) apply independently of CodexForge. No upstream code is bundled; review the license before enabling it. Marketplace updates are managed by Codex, not pinned by CodexForge.

Register the marketplace during installation:

```bash
CODEXFORGE_ENABLE_TOKEN_OPTIMIZER=1 ./install.sh
```

Or, after a normal installation, run `codexforge-token-optimizer register`. In Codex, open `/plugins` and install Token Optimizer. Then explicitly enable the hooks:

```bash
codexforge-token-optimizer enable
```

Restart Codex and review/trust the hooks if prompted. The helper selects the newest installed numeric-version plugin and requests the upstream **balanced** profile, not aggressive Bash rewriting. Headroom and RTK remain responsible for their existing compression layers. Python 3.9+ is required. Token Optimizer reads local session logs and can retain source snippets and checkpoints; consult its [privacy policy](https://github.com/alexgreensh/token-optimizer/blob/main/PRIVACY.md). No dashboard server is started by CodexForge.

```bash
codexforge-token-optimizer doctor
codexforge-token-optimizer report
codexforge-token-optimizer dashboard
```

Finish one Codex turn before checking hook execution. Reported API-equivalent savings are not subscription quota guarantees. To remove the hooks, run `codexforge-token-optimizer disable` before uninstalling CodexForge. Remove the external plugin separately via `/plugins` if desired; session data is retained. The normal CodexForge uninstall removes only its helper, not the external plugin or its hooks.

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
