#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STACK_HOME="${HOME}/.codex-stack"
BIN_DIR="${HOME}/.local/bin"
SKILL_DIR="${HOME}/.agents/skills/codexforge-computer-use"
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

for cmd in node npm; do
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

mkdir -p "${BIN_DIR}" "${SKILL_DIR}"
if [[ -f "${SKILL_DIR}/SKILL.md" ]] && ! grep -Fq "<!-- Managed by CodexForge -->" "${SKILL_DIR}/SKILL.md"; then
  echo "Refusing to overwrite an unmanaged skill: ${SKILL_DIR}/SKILL.md" >&2
  exit 1
fi
printf '#!/usr/bin/env bash\nexec %q %q "$@"\n' "${NODE_BIN}" "${OCU_BIN}" > "${BIN_DIR}/codexforge-ocu"
chmod +x "${BIN_DIR}/codexforge-ocu"
cp "${ROOT}/templates/skills/codexforge-computer-use/SKILL.md" "${SKILL_DIR}/SKILL.md"
if [[ "${CODEXFORGE_OCU_MCP:-0}" == 1 ]]; then
  command -v codex >/dev/null || { echo "Codex required for optional MCP registration." >&2; exit 1; }
  if codex mcp get open-computer-use >/dev/null 2>&1 || codex mcp get open_computer_use >/dev/null 2>&1; then
    printf '%s\n' "Existing Open Computer Use MCP registration preserved."
  else
    codex mcp add open-computer-use -- "${NODE_BIN}" "${OCU_BIN}" mcp
  fi
  touch "${STACK_HOME}/ocu-mcp"
else
  rm -f "${STACK_HOME}/ocu-mcp"
  echo "CLI mode: no new MCP registered. Existing registrations are preserved; remove them explicitly if no longer needed."
fi
rm -f "${STACK_HOME}/skip-ocu"
printf '%s\n' "Open Computer Use CLI and shared skill installed. Restart Zeron/agents. Run codexforge-ocu doctor to review permissions."
