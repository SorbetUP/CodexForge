#!/usr/bin/env bash
# Read-only inventory of Bazzite/Atomic storage; never invokes cleanup or sudo.
set -euo pipefail

detect() {
  [[ -r "$1" ]] && grep -Eiq '^(ID|VARIANT_ID|IMAGE_ID)="?bazzite([-"_[:space:]]|$)' "$1"
}

if [[ "${1:-}" == --detect ]]; then
  detect "${2:-/etc/os-release}"
  exit
fi
case "${1:-}" in
  ""|--sizes) ;;
  *) echo "Usage: $0 [--sizes|--detect [os-release]]" >&2; exit 2 ;;
esac
[[ "$(uname -s)" == Linux ]] || { echo "Linux only." >&2; exit 2; }
[[ "$(id -u)" != 0 ]] || { echo "Run on the host as your regular user, not root." >&2; exit 2; }
if ! detect /etc/os-release; then
  echo "[warning] Bazzite not detected; results may describe a container or another distro."
fi
command -v timeout >/dev/null || { echo "GNU timeout is required." >&2; exit 1; }

# Bound both runtime and number of displayed lines; retain explicit failures.
run() {
  local title="$1" rc=0
  shift
  printf '\n=== %s ===\n' "$title"
  if ! command -v "$1" >/dev/null; then
    echo "[unavailable] $1 not installed"
    return 0
  fi
  timeout -k 2s 20s "$@" 2>&1 | awk 'NR<=60 {print} NR==61 {print "[output truncated; query separately for details]"}' || rc=$?
  if [[ "$rc" != 0 ]]; then echo "[partial/unavailable] command exit $rc"; fi
}

run 'Filesystem usage (not reclaimable bytes)' df -hT / "$HOME" /var
run 'Local filesystem mounts' findmnt -rn -o TARGET,FSTYPE,SOURCE -t btrfs,ext4,xfs,ntfs,ntfs3
run 'Bootable image status' bootc status
run 'OSTree deployments and rollback' rpm-ostree status
run 'Flatpak applications and runtimes (user)' flatpak list --user --columns=application,branch,size
run 'Flatpak applications and runtimes (system)' flatpak list --system --columns=application,branch,size
run 'Rootless Podman usage (rootful store not inspected)' podman system df
run 'Rootless containers (including stopped)' podman ps -a --format '{{.Names}} {{.Status}} {{.Image}}'
run 'Distrobox containers' distrobox list
run 'Journal usage (subject to access permissions)' journalctl --disk-usage
run 'Official maintenance recipe (inspect only)' ujust --show clean-system

printf '\n=== Steam and application storage ===\n'
# Report real paths once; do not follow links into mounted game libraries.
seen=()
for path in "$HOME/.local/share/Steam/steamapps" "$HOME/.steam/steam/steamapps" "$HOME/.var/app/com.valvesoftware.Steam/.local/share/Steam/steamapps" "$HOME/.var/app" "$HOME/.local/share/containers/storage" "$HOME/.local/share/flatpak" /var/lib/flatpak /var/lib/containers/storage /var/lib/waydroid /var/lib/libvirt/images; do
  [[ -d "$path" ]] || continue
  real="$(readlink -f -- "$path")" || continue
  duplicate=0
  for old in "${seen[@]}"; do [[ "$old" != "$real" ]] || duplicate=1; done
  [[ "$duplicate" == 0 ]] || continue
  seen+=("$real")
  printf '%s\n' "$real"
  if [[ "$path" == */steamapps ]]; then
    [[ ! -f "$real/libraryfolders.vdf" ]] || printf '  Additional libraries: inspect %s/libraryfolders.vdf\n' "$real"
    for sub in common compatdata shadercache downloading workshop; do
      [[ ! -d "$real/$sub" ]] || printf '  %s/%s\n' "$real" "$sub"
    done
  fi
  if [[ "${1:-}" == --sizes ]]; then
    run "Allocated bytes, may overlap or share extents: $real" du -x -s -B1 -- "$real"
  fi
done
printf '\nNo deletion requested. Do not sum overlapping paths or shared extents. Preserve rollback deployments, Flatpak app data, Proton prefixes/saves and container volumes.\n'
