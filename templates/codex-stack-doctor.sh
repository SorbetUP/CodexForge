#!/usr/bin/env bash
set -euo pipefail

STACK_HOME="__STACK_HOME__"
HEADROOM_BIN="__HEADROOM_BIN__"
CODEX_DIR="__CODEX_DIR__"

check() {
  local name="$1"
  local cmd="$2"
  if eval "${cmd}" >/dev/null 2>&1; then
    printf '[ok] %s\n' "${name}"
  else
    printf '[ko] %s\n' "${name}"
  fi
}

check "codex present" "command -v codex"
check "rtk present" "command -v rtk"
check "headroom present" "[ -x '${HEADROOM_BIN}' ]"
check "codex-stack config" "[ -f '${CODEX_DIR}/CODEX_STACK.md' ]"
check "codex AGENTS" "[ -f '${CODEX_DIR}/AGENTS.md' ]"
check "codex-stack wrapper" "~/.local/bin/codex-stack --version"

if [[ -f "${STACK_HOME}/skip-ocu" ]]; then
  printf '[skip] Open Computer Use (disabled at install)\n'
else
  check "Open Computer Use runtime" "[ -x '${HOME}/.local/share/codexforge/open-computer-use/node_modules/.bin/open-computer-use' ] || command -v open-computer-use"
  check "Open Computer Use CLI" "[ -x '${HOME}/.local/bin/codexforge-ocu' ]"
  check "Open Computer Use shared skill" "[ -f '${HOME}/.agents/skills/codexforge-computer-use/SKILL.md' ]"
  if [[ -f "${STACK_HOME}/ocu-mcp" ]]; then
    check "Open Computer Use MCP (opt-in)" "codex mcp get open-computer-use || codex mcp get open_computer_use"
  fi
fi

if [[ -f "${STACK_HOME}/skip-mole" ]]; then
  printf '[skip] Mole (disabled or unsupported OS)\n'
else
  check "Mole CLI" "command -v mo || [ -x '${HOME}/.local/bin/mo' ] || command -v mole"
  check "Storage audit skill" "[ -f '${HOME}/.agents/skills/storage-audit/SKILL.md' ]"
fi

printf '%s\n' "Stack home: ${STACK_HOME}"
