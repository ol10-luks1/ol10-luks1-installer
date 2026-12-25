#!/usr/bin/env bash
# Rebuild the installer runtime after changing Anaconda's documented LUKS default.
set -Eeuo pipefail
source "$(dirname "$0")/common.sh"
load_config
for cmd in unsquashfs mksquashfs file grep sha256sum sudo gcc; do require_command "$cmd"; done

input=${1:-"$(iso_tree_path)/$INSTALL_IMAGE_PATH"}
output=${2:-"$(patched_install_image_path)"}
[[ -f "$input" ]] || { echo "Installer image not found: $input" >&2; exit 1; }
[[ $(file -b "$input") == *Squashfs* ]] || { echo "Expected a SquashFS installer image: $input" >&2; exit 1; }

work=$(mktemp -d "${TMPDIR:-/tmp}/ol10-luks1.XXXXXX")
trap 'sudo rm -rf "$work"' EXIT
preload="$work/selinux-xattr.so"
gcc -shared -fPIC -O2 -o "$preload" "$PROJECT_ROOT/scripts/selinux-xattr-preload.c"
# OL10 U3's install.img is itself the installer-root SquashFS. Extract as root
# to preserve its root ownership. The host policy rejects the image's SELinux
# labels, so remember those bytes and put them back into the rebuilt image.
# Without them the installer runs unlabeled and efibootmgr cannot create the
# firmware boot entry.
sudo mkdir -p "$work/xattr-store"
sudo env LD_PRELOAD="$preload" SELINUX_XATTR_STORE="$work/xattr-store" \
  unsquashfs -quiet -d "$work/squashfs" "$input"
config="$work/squashfs/etc/anaconda/anaconda.conf"
[[ -f "$config" ]] || { echo "Missing Anaconda configuration: $config" >&2; exit 1; }
[[ $(sudo grep -c '^luks_version = luks2$' "$config") -eq 1 ]] || {
  echo 'Expected exactly one luks_version = luks2 line in the upstream installer.' >&2; exit 1;
}
sudo sed -i 's/^luks_version = luks2$/luks_version = luks1/' "$config"
sudo grep -qx 'luks_version = luks1' "$config"

mkdir -p "$(dirname "$output")"
sudo env LD_PRELOAD="$preload" SELINUX_XATTR_STORE="$work/xattr-store" \
  mksquashfs "$work/squashfs" "$output" -noappend -comp xz -no-progress
sudo chown "$(id -u):$(id -g)" "$output"
printf 'Patched installer image: %s\nSHA-256: %s\n' "$output" "$(sha256sum "$output" | awk '{print $1}')"
