#!/usr/bin/env bash
set -euo pipefail

MARKETPLACE="alexgreensh/token-optimizer"
CACHE="${CODEX_HOME:-${HOME}/.codex}/plugins/cache/alexgreensh-token-optimizer/token-optimizer"

resolve_measure() {
  python3 - "$CACHE" <<'PY'
from pathlib import Path
import re
import sys
root = Path(sys.argv[1])
candidates = []
if root.is_dir():
    for path in root.iterdir():
        match = re.fullmatch(r"v?(\d+(?:\.\d+)*)(?:[-+].*)?", path.name)
        measure = path / "skills/token-optimizer/scripts/measure.py"
        if match and measure.is_file():
            candidates.append((tuple(map(int, match.group(1).split("."))), path.name == match.group(0) and "-" not in path.name, path.name, measure))
if not candidates:
    sys.exit("Install Token Optimizer from the Codex /plugins menu first.")
print(max(candidates)[-1])
PY
}

case "${1:-}" in
  register)
    command -v codex >/dev/null || { echo "Codex CLI required." >&2; exit 1; }
    echo "Token Optimizer: external, PolyForm Noncommercial license."
    echo "Personal noncommercial use only unless separately permitted."
    if command -v python3 >/dev/null && resolve_measure >/dev/null 2>&1; then
      echo "Token Optimizer plugin already present."
    elif codex plugin marketplace list 2>/dev/null | grep -Eq 'alexgreensh[-/]token-optimizer'; then
      echo "Token Optimizer marketplace already registered."
    else
      codex plugin marketplace add "$MARKETPLACE"
    fi
    echo "In Codex, open /plugins and install Token Optimizer, then run:"
    echo "  codexforge-token-optimizer enable"
    ;;
  enable|doctor|report|dashboard|disable)
    command -v python3 >/dev/null || { echo "Python 3.9+ required." >&2; exit 1; }
    python3 -c 'import sys; sys.exit(0 if sys.version_info >= (3, 9) else 1)' || { echo "Python 3.9+ required." >&2; exit 1; }
    MEASURE="$(resolve_measure)"
    export TOKEN_OPTIMIZER_RUNTIME=codex
    case "$1" in
      enable)
        # Explicit profile: avoid experimental command rewriting alongside RTK.
        python3 "$MEASURE" codex-install --profile balanced
        echo "Restart Codex, review the hooks, then run codexforge-token-optimizer doctor."
        ;;
      doctor) python3 "$MEASURE" codex-doctor --project "$PWD" ;;
      report) python3 "$MEASURE" report ;;
      dashboard) python3 "$MEASURE" dashboard --user ;;
      disable) python3 "$MEASURE" codex-install --uninstall ;;
    esac
    ;;
  *)
    echo "Usage: codexforge-token-optimizer {register|enable|doctor|report|dashboard|disable}" >&2
    exit 2
    ;;
esac
