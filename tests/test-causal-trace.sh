#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
export HOME="$TMP/home"
mkdir -p "$HOME"
DEST="$HOME/.agents/skills/causal-trace/SKILL.md"
SOURCE="$ROOT/skills/causal-trace/SKILL.md"
bash "$ROOT/install-causal-trace.sh"
cmp "$SOURCE" "$DEST"
bash "$ROOT/install-causal-trace.sh"
cmp "$SOURCE" "$DEST"
bash "$ROOT/install-causal-trace.sh" uninstall
test ! -e "$DEST"
mkdir -p "$(dirname "$DEST")"
printf 'custom\n' > "$DEST"
bash "$ROOT/install-causal-trace.sh"
test "$(cat "$DEST")" = custom
bash "$ROOT/install-causal-trace.sh" uninstall
test "$(cat "$DEST")" = custom
rm "$DEST"
bash "$ROOT/install-causal-trace.sh"
printf '\nlocal change\n' >> "$DEST"
bash "$ROOT/install-causal-trace.sh"
grep -q 'local change' "$DEST"
bash "$ROOT/install-causal-trace.sh" uninstall
grep -q 'local change' "$DEST"
echo "Causal Trace installation tests passed."
