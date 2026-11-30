#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SOURCE="$ROOT/skills/causal-trace/SKILL.md"
DIR="$HOME/.agents/skills/causal-trace"
DEST="$DIR/SKILL.md"
STAMP="$HOME/.codex-stack/installed-causal-trace.md"

# Never follow a user-provided skill directory/file symlink or remove custom files.
if [[ -L "$DIR" || -L "$DEST" || -L "$STAMP" ]]; then
  echo "Causal Trace: existing symlink preserved."
  exit 0
fi

case "${1:-install}" in
  install)
    if [[ -e "$DEST" ]] && { [[ ! -f "$STAMP" ]] || ! cmp -s "$DEST" "$STAMP"; }; then
      echo "Causal Trace: existing skill preserved (not managed or locally modified)."
      exit 0
    fi
    mkdir -p "$DIR" "$(dirname "$STAMP")"
    cp "$SOURCE" "$DEST"
    cp "$SOURCE" "$STAMP"
    echo "Causal Trace installed: $DEST"
    ;;
  uninstall)
    if [[ -f "$STAMP" && -f "$DEST" ]] && cmp -s "$DEST" "$STAMP"; then
      rm -- "$DEST"
      rmdir "$DIR" 2>/dev/null || true
    fi
    rm -f -- "$STAMP"
    ;;
  *)
    echo "Usage: $0 [install|uninstall]" >&2
    exit 2
    ;;
esac
