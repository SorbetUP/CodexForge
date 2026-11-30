#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/skills/storage-audit/scripts/bazzite-audit.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
for line in 'ID=bazzite' 'VARIANT_ID="bazzite-deck"' 'IMAGE_ID="bazzite-nvidia-open-testing-45.20261014"'; do
  printf '%s\n' "$line" > "$TMP/os-release"
  bash "$SCRIPT" --detect "$TMP/os-release"
done
printf 'ID=fedora\nID_LIKE=bazzite\n' > "$TMP/os-release"
if bash "$SCRIPT" --detect "$TMP/os-release"; then exit 1; fi
if bash "$SCRIPT" --bad; then exit 1; fi
export HOME="$TMP/home" PATH="$TMP/bin:$PATH"
mkdir -p "$TMP/bin" "$HOME/.local/share/Steam/steamapps/compatdata" "$HOME/.steam"
ln -s "$HOME/.local/share/Steam" "$HOME/.steam/steam"
for cmd in uname id timeout; do
  cat > "$TMP/bin/$cmd" <<'SH'
#!/usr/bin/env bash
case "${0##*/}" in
  uname) echo Linux ;;
  id) echo 1000 ;;
  timeout) printf 'MOCK %s\n' "$*"; [[ "$*" != *"bootc status"* ]] ;;
esac
SH
  chmod +x "$TMP/bin/$cmd"
done
for cmd in df findmnt bootc rpm-ostree flatpak podman distrobox journalctl ujust du; do
  ln -s timeout "$TMP/bin/$cmd"
done
bash "$SCRIPT" > "$TMP/out"
grep -F 'MOCK -k 2s 20s ujust --show clean-system' "$TMP/out"
grep -F '[partial/unavailable] command exit 1' "$TMP/out"
grep -F 'compatdata' "$TMP/out"
test "$(grep -Fx -c "$HOME/.local/share/Steam/steamapps" "$TMP/out")" = 1
! grep -F 'MOCK -k 2s 20s du' "$TMP/out"
bash "$SCRIPT" --sizes > "$TMP/sizes"
grep -F 'MOCK -k 2s 20s du -x -s -B1 --' "$TMP/sizes"
echo "Bazzite audit tests passed."
