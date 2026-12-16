#!/usr/bin/env bash
# Rebuilds the installer runtime after changing Anaconda's documented LUKS default.
set -Eeuo pipefail
source "$(dirname "$0")/common.sh"
load_config
for cmd in unsquashfs mksquashfs guestfish file grep sha256sum; do require_command "$cmd"; done

input=${1:-"$(iso_tree_path)/$INSTALL_IMAGE_PATH"}
output=${2:-"$(patched_install_image_path)"}
[[ -f "$input" ]] || { echo "Installer image not found: $input" >&2; exit 1; }
[[ $(file -b "$input") == *Squashfs* ]] || { echo "Expected a SquashFS installer image: $input" >&2; exit 1; }

work=$(mktemp -d "${TMPDIR:-/tmp}/ol10-luks1.XXXXXX")
trap 'rm -rf "$work"' EXIT
unsquashfs -quiet -d "$work/squashfs" "$input"
rootfs=$(find "$work/squashfs" -type f -path '*/LiveOS/rootfs.img' -print -quit)
[[ -n "$rootfs" ]] || { echo 'Expected LiveOS/rootfs.img in install.img; refusing unsupported layout.' >&2; exit 1; }

config_copy="$work/anaconda.conf"
guestfish --ro -a "$rootfs" run : mount-ro /dev/sda / : download /etc/anaconda/anaconda.conf "$config_copy"
[[ $(grep -c '^luks_version = luks2$' "$config_copy") -eq 1 ]] || {
  echo 'Expected exactly one luks_version = luks2 line in the upstream installer.' >&2; exit 1;
}
sed -i 's/^luks_version = luks2$/luks_version = luks1/' "$config_copy"
[[ $(grep -c '^luks_version = luks1$' "$config_copy") -eq 1 ]] || {
  echo 'LUKS1 configuration update failed.' >&2; exit 1;
}
guestfish --rw -a "$rootfs" run : mount /dev/sda / : upload "$config_copy" /etc/anaconda/anaconda.conf

mkdir -p "$(dirname "$output")"
# Oracle's installer image uses SquashFS. xz produces a broadly compatible image;
# source-image compression changes are visible in the build manifest.
mksquashfs "$work/squashfs" "$output" -noappend -comp xz -all-root -no-progress
printf 'Patched installer image: %s\nSHA-256: %s\n' "$output" "$(sha256sum "$output" | awk '{print $1}')"
