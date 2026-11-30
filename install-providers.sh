#!/usr/bin/env bash
# Install native provider integrations; no additional MCP servers.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SELECTION="${CODEXFORGE_PROVIDERS:-auto}"
TOKEN_OPT="${CODEXFORGE_ENABLE_TOKEN_OPTIMIZER:-0}"
TO_TAG="v5.13.85"
TO_HOME="${HOME}/.local/share/codexforge/token-optimizer/${TO_TAG}"
FAIL=0

if [[ $# -ne 0 ]]; then
  echo "Usage: CODEXFORGE_PROVIDERS=codex,claude,vibe,gemini,antigravity CODEXFORGE_ENABLE_TOKEN_OPTIMIZER=1 $0" >&2
  exit 2
fi
command -v rtk >/dev/null || { echo "Install/update RTK first (./install.sh or https://github.com/rtk-ai/rtk)." >&2; exit 1; }

selected=()
if [[ "$SELECTION" == auto ]]; then
  for agent in codex claude vibe gemini antigravity; do
    binary="$agent"
    [[ "$agent" != antigravity ]] || binary=agy
    if command -v "$binary" >/dev/null; then selected+=("$agent"); fi
  done
else
  IFS=, read -r -a selected <<< "$SELECTION"
fi
if [[ ${#selected[@]} -eq 0 ]]; then
  echo "[skip] No provider binaries on PATH. Select explicitly with CODEXFORGE_PROVIDERS (including Zeron-managed providers)."
  exit 0
fi
for agent in "${selected[@]}"; do
  case "$agent" in codex|claude|vibe|gemini|antigravity) ;; *)
    echo "Unknown provider: $agent" >&2; exit 2 ;;
  esac
done

configure_rtk() {
  case "$1" in
    codex) rtk init -g --codex --auto-patch ;;
    claude) rtk init -g --auto-patch ;;
    vibe) rtk init -g --agent vibe --hook-only --auto-patch ;;
    gemini) rtk init -g --gemini --auto-patch ;;
    antigravity) rtk init -g --agent antigravity --auto-patch ;;
  esac
}

configure_token_optimizer() {
  case "$1" in
    codex)
      if ! command -v codex >/dev/null; then
        echo "[manual] Codex binary not on PATH. Run codexforge-token-optimizer register in its native environment."; return 0
      fi
      bash "$ROOT/templates/codexforge-token-optimizer.sh" register || return
      if codex plugin add --help >/dev/null 2>&1; then
        codex plugin add token-optimizer@alexgreensh-token-optimizer || return
        bash "$ROOT/templates/codexforge-token-optimizer.sh" enable || return
      else
        echo "[manual] Install Token Optimizer in Codex /plugins, then run codexforge-token-optimizer enable (older CLI)."
      fi
      ;;
    claude)
      if ! command -v claude >/dev/null; then
        echo "[manual] Claude CLI not on PATH. Use /plugin marketplace add alexgreensh/token-optimizer and /plugin install token-optimizer@alexgreensh-token-optimizer."; return 0
      fi
      if ! claude plugin marketplace list 2>/dev/null | grep -Eq 'alexgreensh[-/]token-optimizer'; then
        claude plugin marketplace add alexgreensh/token-optimizer || return
      fi
      if ! claude plugin list 2>/dev/null | grep -Fq 'token-optimizer@alexgreensh-token-optimizer'; then
        claude plugin install token-optimizer@alexgreensh-token-optimizer || return
      fi
      echo "[manual] Run /token-optimizer once in native Claude Code to review consent and activate hooks."
      ;;
    antigravity)
      command -v git >/dev/null || return 1
      mkdir -p "$(dirname "$TO_HOME")" || return
      if [[ ! -e "$TO_HOME" ]]; then
        git clone --depth 1 --branch "$TO_TAG" https://github.com/alexgreensh/token-optimizer.git "$TO_HOME" || return
      fi
      # Never execute an unrelated checkout or locally modified installer.
      [[ "$(git -C "$TO_HOME" remote get-url origin)" == https://github.com/alexgreensh/token-optimizer.git ]] || return 1
      [[ "$(git -C "$TO_HOME" rev-parse HEAD)" == "$(git -C "$TO_HOME" rev-parse "$TO_TAG^{commit}")" ]] || return 1
      [[ -z "$(git -C "$TO_HOME" status --porcelain --untracked-files=all)" ]] || return 1
      bash "$TO_HOME/install.sh" --antigravity || return
      echo "[ok] Antigravity Token Optimizer requested (beta). Verify with agy plugin validate ~/.gemini/config/plugins/token-optimizer."
      echo "[note] Both RTK and Token Optimizer offer shell filters. Set TOKEN_OPTIMIZER_BASH_COMPRESS=0 in the agent host environment to prefer RTK; verify actual hook order."
      ;;
    vibe|gemini)
      echo "[unsupported] No dedicated Token Optimizer adapter for $1; RTK and the shared CLI skill remain available."
      ;;
  esac
}

for agent in "${selected[@]}"; do
  echo "=== $agent ==="
  if configure_rtk "$agent"; then
    echo "[ok] RTK configuration requested for $agent"
  else
    echo "[error] RTK configuration failed for $agent; update RTK and review its native configuration." >&2
    FAIL=1
  fi
  if [[ "$TOKEN_OPT" == 1 ]]; then
    echo "[opt-in] External Token Optimizer (PolyForm Noncommercial; separate terms)"
    if ! configure_token_optimizer "$agent"; then
      echo "[error] Token Optimizer setup failed for $agent" >&2
      FAIL=1
    fi
  fi
done

echo "Shared OCU skill: $HOME/.agents/skills/codexforge-computer-use/SKILL.md"
echo "Restart Zeron and start a fresh chat for each configured native harness."
echo "Model providers inside another harness use that harness's hooks, not their model vendor's hooks."
exit "$FAIL"
