#!/usr/bin/env bash
set -euo pipefail

STACK_HOME="${HOME}/.codex-stack"
BIN_DIR="${HOME}/.local/bin"
CODEX_DIR="${HOME}/.codex"

rm -f "${BIN_DIR}/codexforge-ocu" "${BIN_DIR}/codexforge-token-optimizer" "${BIN_DIR}/codex-stack" "${BIN_DIR}/codex-stack-doctor" "${BIN_DIR}/codexforge-gui-enable" "${BIN_DIR}/codexforge-gui-disable" "${BIN_DIR}/codexforge-gui-doctor" "${BIN_DIR}/codexforge-gui-restart"
SKILL="${HOME}/.agents/skills/codexforge-computer-use/SKILL.md"
if [[ -f "$SKILL" ]] && grep -Fq "<!-- Managed by CodexForge -->" "$SKILL"; then
  rm -f "$SKILL"
  rmdir "$(dirname "$SKILL")" 2>/dev/null || true
fi
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
bash "${ROOT_DIR}/install-causal-trace.sh" uninstall
bash "${ROOT_DIR}/install-mole.sh" uninstall
rm -rf "${STACK_HOME}"
launchctl unsetenv OPENAI_BASE_URL >/dev/null 2>&1 || true

if command -v rtk >/dev/null 2>&1; then
  rtk init -g --codex --uninstall >/dev/null 2>&1 || true
fi

if [[ -f "${CODEX_DIR}/AGENTS.md" ]]; then
  python3 - <<'PY'
from pathlib import Path
path = Path.home() / ".codex" / "AGENTS.md"
if path.exists():
    marker = "<!-- CODEX_PORTABLE_STACK -->"
    lines = path.read_text().splitlines()
    out = []
    skip = False
    for line in lines:
        if line.strip() == marker and not skip:
            skip = True
            continue
        if line.strip() == marker and skip:
            skip = False
            continue
        if not skip:
            out.append(line)
    path.write_text("\n".join(out).rstrip() + ("\n" if out else ""))
PY
fi

rm -f "${CODEX_DIR}/CODEX_STACK.md"

printf '%s\n' "Desinstallation terminee."
