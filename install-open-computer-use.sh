#!/usr/bin/env bash
set -euo pipefail

STACK_HOME="${HOME}/.codex-stack"
OCU_HOME="${HOME}/.local/share/codexforge/open-computer-use"
OCU_BIN="${OCU_HOME}/node_modules/.bin/open-computer-use"
OCU_VERSION="1.1.6"

mkdir -p "${STACK_HOME}"
if [[ "${CODEXFORGE_SKIP_OCU:-0}" == 1 ]]; then
  touch "${STACK_HOME}/skip-ocu"
  printf '%s\n' "Open Computer Use skipped."
  exit 0
fi

if [[ "$(uname -s)" == Darwin ]]; then
  macos_major="$(sw_vers -productVersion | cut -d. -f1)"
  if [[ "${macos_major}" -lt 14 ]]; then
    printf '%s\n' "Open Computer Use requires macOS 14+. Set CODEXFORGE_SKIP_OCU=1 to skip." >&2
    exit 1
  fi
fi

for cmd in node npm codex; do
  if ! command -v "${cmd}" >/dev/null 2>&1; then
    printf '%s\n' "Open Computer Use requires ${cmd}. Install it or set CODEXFORGE_SKIP_OCU=1." >&2
    exit 1
  fi
done
NODE_BIN="$(command -v node)"
if ! "${NODE_BIN}" -e 'process.exit(Number(process.versions.node.split(".")[0]) >= 18 ? 0 : 1)'; then
  printf '%s\n' "Open Computer Use requires Node.js 18+." >&2
  exit 1
fi

mkdir -p "${OCU_HOME}"
npm install --prefix "${OCU_HOME}" --save-exact --no-audit --no-fund "open-computer-use@${OCU_VERSION}"
test -x "${OCU_BIN}"
"${NODE_BIN}" "${OCU_BIN}" --version

if codex mcp get open-computer-use >/dev/null 2>&1 || codex mcp get open_computer_use >/dev/null 2>&1; then
  printf '%s\n' "Existing Open Computer Use MCP registration preserved."
else
  codex mcp add open-computer-use -- "${NODE_BIN}" "${OCU_BIN}" mcp
fi
rm -f "${STACK_HOME}/skip-ocu"
printf '%s\n' "Open Computer Use installed. Restart Codex. On macOS, run its doctor command to grant permissions manually."
