#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
export HOME="$TMP/home" MOCK_LOG="$TMP/log" PATH="$TMP/bin:$PATH"
mkdir -p "$HOME" "$TMP/bin"
cat > "$TMP/bin/rtk" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$MOCK_LOG"
SH
chmod +x "$TMP/bin/rtk"
CODEXFORGE_PROVIDERS=codex,claude,vibe,gemini,antigravity bash "$ROOT/install-providers.sh"
grep -Fx 'init -g --codex --auto-patch' "$MOCK_LOG"
grep -Fx 'init -g --auto-patch' "$MOCK_LOG"
grep -Fx 'init -g --agent vibe --hook-only --auto-patch' "$MOCK_LOG"
grep -Fx 'init -g --gemini --auto-patch' "$MOCK_LOG"
grep -Fx 'init -g --agent antigravity --auto-patch' "$MOCK_LOG"
test "$(wc -l < "$MOCK_LOG" | tr -d ' ')" = 5
CODEXFORGE_PROVIDERS=vibe,gemini CODEXFORGE_ENABLE_TOKEN_OPTIMIZER=1 bash "$ROOT/install-providers.sh" > "$TMP/out"
grep -F '[unsupported] No dedicated Token Optimizer adapter for vibe' "$TMP/out"
grep -F '[unsupported] No dedicated Token Optimizer adapter for gemini' "$TMP/out"
if CODEXFORGE_PROVIDERS=unknown bash "$ROOT/install-providers.sh"; then exit 1; fi
# Failure propagates but other providers are still attempted.
cat > "$TMP/bin/rtk" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$MOCK_LOG"
[[ "$*" != *vibe* ]]
SH
if CODEXFORGE_PROVIDERS=vibe,gemini bash "$ROOT/install-providers.sh"; then exit 1; fi
test "$(tail -1 "$MOCK_LOG")" = 'init -g --gemini --auto-patch'

# Mock current native Codex and Claude plugin installation with a fake cache.
cat > "$TMP/bin/codex" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
case "$*" in
  'plugin marketplace list') echo alexgreensh-token-optimizer ;;
  'plugin add --help') exit 0 ;;
  'plugin add token-optimizer@alexgreensh-token-optimizer')
    echo codex-plugin-added >> "$MOCK_LOG"
    dir="$HOME/.codex/plugins/cache/alexgreensh-token-optimizer/token-optimizer/5.13.85/skills/token-optimizer/scripts"
    mkdir -p "$dir"
    cat > "$dir/measure.py" <<'PY'
import os
import sys
assert os.environ["TOKEN_OPTIMIZER_RUNTIME"] == "codex"
with open(os.environ["MOCK_LOG"], "a") as f:
    f.write("codex-measure " + " ".join(sys.argv[1:]) + "\n")
PY
    ;;
  *) exit 2 ;;
esac
SH
cat > "$TMP/bin/claude" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
case "$*" in
  'plugin marketplace list'|'plugin list') exit 0 ;;
  'plugin marketplace add alexgreensh/token-optimizer') echo claude-marketplace-added >> "$MOCK_LOG" ;;
  'plugin install token-optimizer@alexgreensh-token-optimizer') echo claude-plugin-installed >> "$MOCK_LOG" ;;
  *) exit 2 ;;
esac
SH
chmod +x "$TMP/bin/codex" "$TMP/bin/claude"
CODEX_HOME="$HOME/.codex" CODEXFORGE_PROVIDERS=codex,claude CODEXFORGE_ENABLE_TOKEN_OPTIMIZER=1 bash "$ROOT/install-providers.sh"
grep -Fx codex-plugin-added "$MOCK_LOG"
grep -Fx 'codex-measure codex-install --profile balanced' "$MOCK_LOG"
grep -Fx claude-marketplace-added "$MOCK_LOG"
grep -Fx claude-plugin-installed "$MOCK_LOG"
