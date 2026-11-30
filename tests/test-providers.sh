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
