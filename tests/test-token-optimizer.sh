#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
export HOME="$TMP/home" CODEX_HOME="$TMP/custom-codex" MOCK_LOG="$TMP/log"
export PATH="$TMP/bin:$PATH"
mkdir -p "$HOME" "$TMP/bin"
cat > "$TMP/bin/codex" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
if [[ "$*" == "plugin marketplace list" ]]; then
  [[ -f "$HOME/registered" ]] && echo alexgreensh-token-optimizer
elif [[ "$*" == "plugin marketplace add alexgreensh/token-optimizer" ]]; then
  touch "$HOME/registered"
  echo registered >> "$MOCK_LOG"
else
  exit 2
fi
SH
chmod +x "$TMP/bin/codex"
run() { bash "$ROOT/templates/codexforge-token-optimizer.sh" "$@"; }
run register
run register
test "$(grep -c '^registered$' "$MOCK_LOG")" = 1
if run enable; then echo "Missing plugin should fail" >&2; exit 1; fi
for version in 5.9.0 5.10.0; do
  dir="$CODEX_HOME/plugins/cache/alexgreensh-token-optimizer/token-optimizer/$version/skills/token-optimizer/scripts"
  mkdir -p "$dir"
  cat > "$dir/measure.py" <<'PY'
import os
from pathlib import Path
import sys
assert os.environ["TOKEN_OPTIMIZER_RUNTIME"] == "codex"
with open(os.environ["MOCK_LOG"], "a") as f:
    f.write(Path(__file__).parents[3].name + " " + " ".join(sys.argv[1:]) + "\n")
PY
done
run enable
run doctor
run report
run dashboard
run disable
grep -Fx '5.10.0 codex-install --profile balanced' "$MOCK_LOG"
grep -Fx "5.10.0 codex-doctor --project $PWD" "$MOCK_LOG"
grep -Fx '5.10.0 report' "$MOCK_LOG"
grep -Fx '5.10.0 dashboard --user' "$MOCK_LOG"
grep -Fx '5.10.0 codex-install --uninstall' "$MOCK_LOG"
