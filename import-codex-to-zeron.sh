#!/usr/bin/env bash
set -euo pipefail
umask 077
ROOT="$(cd "$(dirname "$0")" && pwd)"
IMPORTER="$ROOT/tools/codex-to-zeron"
VENV="$HOME/.codex-stack/zeron-import-venv"
APPLY=0
ARGS=()
usage() {
  cat <<'HELP'
Usage: ./import-codex-to-zeron.sh [--apply] [--codex-home PATH]
       [--zeron-home PATH] [--batch-size N]
Default: dry run. --apply: backup and import to the local Zeron profile.
Close Zeron and its daemon, and stop Codex or use a stable source snapshot.
Requires Python 3.10+ and prebuilt Loro/zstandard wheels (macOS/Linux).
HELP
}
while (( $# )); do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --apply) APPLY=1; shift ;;
    --codex-home|--zeron-home|--batch-size)
      if (( $# < 2 )) || [[ "$2" == --* ]]; then usage >&2; exit 2; fi
      ARGS+=("$1" "$2"); shift 2 ;;
    *) usage >&2; exit 2 ;;
  esac
done
if [[ "$(uname -s)" != Linux && "$(uname -s)" != Darwin ]]; then
  echo "This importer supports Linux and macOS only." >&2; exit 1
fi
if ! command -v python3 >/dev/null || ! python3 -c 'import sys; sys.exit(sys.version_info < (3,10))'; then
  echo "Python 3.10 or later is required." >&2; exit 1
fi
if [[ ! -x "$VENV/bin/python" ]]; then
  mkdir -p "$(dirname "$VENV")"
  python3 -m venv "$VENV"
fi
PY="$VENV/bin/python"
if ! "$PY" -c 'from importlib.metadata import version; import loro, zstandard; assert version("loro") == "1.17.1"; assert (0,23) <= tuple(map(int,version("zstandard").split(".")[:2])) < (1,0)' >/dev/null 2>&1; then
  "$PY" -m pip install --only-binary=:all: -r "$IMPORTER/requirements.txt"
fi
# Use ${ARGS[@]+"${ARGS[@]}"} for Bash 3.2 and empty arrays under nounset.
if (( ! APPLY )); then
  exec "$PY" -u "$IMPORTER/codex_to_zeron.py" ${ARGS[@]+"${ARGS[@]}"}
fi
# A plan contains private metadata. Keep it outside the repository and remove it.
WORK="$(mktemp -d "${TMPDIR:-/tmp}/codexforge-zeron.XXXXXXXX")"
trap 'rm -rf -- "$WORK"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
"$PY" -u "$IMPORTER/codex_to_zeron.py" ${ARGS[@]+"${ARGS[@]}"} --save-plan "$WORK/plan.json"
"$PY" -u "$IMPORTER/codex_to_zeron.py" ${ARGS[@]+"${ARGS[@]}"} --plan-file "$WORK/plan.json" --apply --run-batches
