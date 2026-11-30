#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
export HOME="$TMP/home" MOCK_LOG="$TMP/log" PATH="$TMP/bin:$PATH"
mkdir -p "$HOME" "$TMP/bin"
cat > "$TMP/bin/uname" <<'MOCK'
#!/usr/bin/env bash
echo "$MOCK_OS"
MOCK
cat > "$TMP/bin/curl" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >> "$MOCK_LOG"
while [[ "$1" != -o ]]; do shift; done
cat > "$2" <<'INSTALL'
#!/usr/bin/env bash
set -euo pipefail
printf 'installer %s\n' "$*" >> "$MOCK_LOG"
mkdir -p "$HOME/.local/bin"
cat > "$HOME/.local/bin/mo" <<'BIN'
#!/usr/bin/env bash
echo Mole version mock
BIN
chmod +x "$HOME/.local/bin/mo"
INSTALL
MOCK
cat > "$TMP/bin/git" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
[[ "$1" == hash-object ]]
case "${MOCK_BAD_HASH:-0}:$MOCK_OS" in
  0:Darwin) echo 829a640c16f4a3b05ee2ac0eb4db411ec94155da ;;
  0:Linux) echo 42f53338899295955a7e980898c191ea6ec307d5 ;;
  *) echo bad ;;
esac
MOCK
chmod +x "$TMP/bin/"*
run() { bash "$ROOT/install-mole.sh" "$@"; }
export MOCK_OS=Linux
CODEXFORGE_SKIP_MOLE=1 run
test -f "$HOME/.codex-stack/skip-mole"
test ! -e "$MOCK_LOG"
if MOCK_BAD_HASH=1 run; then echo 'Expected integrity failure' >&2; exit 1; fi
test ! -e "$HOME/.local/bin/mo"
run
grep -F 'V0.8.0-linux/install.sh' "$MOCK_LOG"
grep -Fx 'installer --version 0.8.0' "$MOCK_LOG"
test ! -e "$HOME/.codex-stack/skip-mole"
DEST="$HOME/.agents/skills/storage-audit/SKILL.md"
cmp "$ROOT/skills/storage-audit/SKILL.md" "$DEST"
AUDIT="$HOME/.agents/skills/storage-audit/scripts/bazzite-audit.sh"
cmp "$ROOT/skills/storage-audit/scripts/bazzite-audit.sh" "$AUDIT"
run
test "$(grep -c '^installer ' "$MOCK_LOG")" = 1
run uninstall
test ! -e "$DEST"
test ! -e "$AUDIT"
test -x "$HOME/.local/bin/mo"
rm "$HOME/.local/bin/mo"
export MOCK_OS=Darwin
run
grep -F 'V1.75.0/install.sh' "$MOCK_LOG"
grep -Fx "installer 1.75.0 --prefix $HOME/.local/bin" "$MOCK_LOG"
printf '\nlocal edit\n' >> "$DEST"
run
run uninstall
grep -F 'local edit' "$DEST"
export MOCK_OS=Other
run
test -f "$HOME/.codex-stack/skip-mole"
echo 'Mole integration tests passed.'
