#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "${TMP}"' EXIT
export HOME="${TMP}/home"
export MOCK_LOG="${TMP}/log"
export PATH="${TMP}/bin:${PATH}"
mkdir -p "${HOME}" "${TMP}/bin"
cat > "${TMP}/bin/uname" <<'SH'
#!/usr/bin/env bash
echo Linux
SH
cat > "${TMP}/bin/node" <<'SH'
#!/usr/bin/env bash
exit 0
SH
cat > "${TMP}/bin/npm" <<'SH'
#!/usr/bin/env bash
set -eu
test "$1" = install
test "$2" = --prefix
mkdir -p "$3/node_modules/.bin"
touch "$3/node_modules/.bin/open-computer-use"
chmod +x "$3/node_modules/.bin/open-computer-use"
printf '%s\n' "$*" >> "$MOCK_LOG"
SH
cat > "${TMP}/bin/codex" <<'SH'
#!/usr/bin/env bash
set -eu
if [[ "$1 $2" == "mcp get" ]]; then
  test -f "$HOME/registered" && test "$3" = open-computer-use
elif [[ "$1 $2" == "mcp add" ]]; then
  test "$3" = open-computer-use
  test "$4" = --
  test -x "$5"
  test -x "$6"
  test "$7" = mcp
  touch "$HOME/registered"
  echo registered >> "$MOCK_LOG"
else
  exit 2
fi
SH
chmod +x "${TMP}/bin/"*
CODEXFORGE_SKIP_OCU=1 bash "${ROOT}/install-open-computer-use.sh"
test -f "${HOME}/.codex-stack/skip-ocu"
test ! -f "${MOCK_LOG}"
bash "${ROOT}/install-open-computer-use.sh"
test ! -f "${HOME}/.codex-stack/skip-ocu"
test ! -f "${HOME}/registered"
test -x "${HOME}/.local/bin/codexforge-ocu"
test -f "${HOME}/.agents/skills/codexforge-computer-use/SKILL.md"
CODEXFORGE_OCU_MCP=1 bash "${ROOT}/install-open-computer-use.sh"
test -f "${HOME}/registered"
grep -q 'open-computer-use@1.1.6' "${MOCK_LOG}"
CODEXFORGE_OCU_MCP=1 bash "${ROOT}/install-open-computer-use.sh"
test "$(grep -c '^registered$' "${MOCK_LOG}")" = 1
