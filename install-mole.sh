#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SOURCE="$ROOT/skills/storage-audit/SKILL.md"
DIR="$HOME/.agents/skills/storage-audit"
DEST="$DIR/SKILL.md"
STACK="$HOME/.codex-stack"
STAMP="$STACK/installed-storage-audit.md"
BIN="$HOME/.local/bin"
AUDIT_SOURCE="$ROOT/skills/storage-audit/scripts/bazzite-audit.sh"
AUDIT_DEST="$DIR/scripts/bazzite-audit.sh"
AUDIT_STAMP="$STACK/installed-bazzite-audit.sh"

skill_safe() {
  [[ ! -L "$DIR" && ! -L "$DEST" && ! -L "$STAMP" ]]
}

case "${1:-install}" in
  uninstall)
    if [[ ! -L "$DIR" && ! -L "$DIR/scripts" && ! -L "$AUDIT_DEST" && ! -L "$AUDIT_STAMP" && -f "$AUDIT_STAMP" && -f "$AUDIT_DEST" ]] && cmp -s "$AUDIT_DEST" "$AUDIT_STAMP"; then
      rm -- "$AUDIT_DEST"
      rmdir "$DIR/scripts" 2>/dev/null || true
    fi
    if [[ ! -L "$AUDIT_STAMP" ]]; then rm -f -- "$AUDIT_STAMP"; fi
    if skill_safe && [[ -f "$STAMP" && -f "$DEST" ]] && cmp -s "$DEST" "$STAMP"; then
      rm -- "$DEST"
      rmdir "$DIR" 2>/dev/null || true
    fi
    if [[ ! -L "$STAMP" ]]; then rm -f -- "$STAMP"; fi
    exit 0
    ;;
  install) ;;
  *) echo "Usage: $0 [install|uninstall]" >&2; exit 2 ;;
esac

mkdir -p "$STACK"
if [[ "${CODEXFORGE_SKIP_MOLE:-0}" == 1 ]]; then
  touch "$STACK/skip-mole"
  echo "[skip] Mole disabled at install."
  exit 0
fi

case "$(uname -s)" in
  Darwin) TAG=V1.75.0; VERSION=1.75.0; BLOB=829a640c16f4a3b05ee2ac0eb4db411ec94155da; ARGS=("$VERSION" --prefix "$BIN") ;;
  Linux) TAG=V0.8.0-linux; VERSION=0.8.0; BLOB=42f53338899295955a7e980898c191ea6ec307d5; ARGS=(--version "$VERSION") ;;
  *) touch "$STACK/skip-mole"; echo "[skip] Mole integration supports macOS/Linux."; exit 0 ;;
esac

# Prefer a working existing installation, including Homebrew or ~/.local/bin.
MO=""
for candidate in "$(command -v mo || true)" "$BIN/mo" "$(command -v mole || true)"; do
  if [[ -n "$candidate" && -x "$candidate" ]] && "$candidate" --version 2>/dev/null | grep -qi mole; then
    MO="$candidate"
    break
  fi
done
if [[ -z "$MO" ]]; then
  if [[ -e "$BIN/mo" || -L "$BIN/mo" || -e "$BIN/mole" || -L "$BIN/mole" ]] || command -v mo >/dev/null || command -v mole >/dev/null; then
    echo "Existing mo/mole command is not recognized; refusing to overwrite it. Set CODEXFORGE_SKIP_MOLE=1 to skip." >&2
    exit 1
  fi
  for cmd in curl git; do
    command -v "$cmd" >/dev/null || { echo "$cmd is required to install Mole." >&2; exit 1; }
  done
  mkdir -p "$BIN"
  TMP="$(mktemp -d)"
  trap 'rm -rf -- "$TMP"' EXIT
  curl -fsSL --retry 2 --connect-timeout 10 --max-time 120 "https://raw.githubusercontent.com/tw93/Mole/$TAG/install.sh" -o "$TMP/install.sh"
  [[ "$(git hash-object "$TMP/install.sh")" == "$BLOB" ]] || { echo "Mole installer integrity mismatch." >&2; exit 1; }
  bash "$TMP/install.sh" "${ARGS[@]}"
  MO="$BIN/mo"
  "$MO" --version | grep -qi mole || { echo "Mole installation could not be verified." >&2; exit 1; }
else
  echo "[ok] Existing Mole preserved: $MO"
fi

if skill_safe && { [[ ! -e "$DEST" ]] || { [[ -f "$STAMP" ]] && cmp -s "$DEST" "$STAMP"; }; }; then
  mkdir -p "$DIR"
  cp "$SOURCE" "$DEST"
  cp "$SOURCE" "$STAMP"
  if [[ ! -L "$DIR/scripts" && ! -L "$AUDIT_DEST" && ! -L "$AUDIT_STAMP" ]] && { [[ ! -e "$AUDIT_DEST" ]] || { [[ -f "$AUDIT_STAMP" ]] && cmp -s "$AUDIT_DEST" "$AUDIT_STAMP"; }; }; then
    mkdir -p "$DIR/scripts"
    cp "$AUDIT_SOURCE" "$AUDIT_DEST"
    cp "$AUDIT_SOURCE" "$AUDIT_STAMP"
  else
    echo "[skip] Existing custom Bazzite audit script preserved."
  fi
else
  echo "[skip] Existing custom or symlinked storage-audit skill preserved."
fi
if [[ "$(uname -s)" == Linux ]] && bash "$AUDIT_SOURCE" --detect; then
  echo "[ok] Bazzite detected: use storage-audit with the Bazzite inventory script; no system layering required."
fi
rm -f -- "$STACK/skip-mole"
echo "[ok] Mole available; storage-audit skill at $DEST. No cleanup was run."
