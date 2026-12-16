#!/usr/bin/env bash
set -Eeuo pipefail
source "$(dirname "$0")/common.sh"
load_config
for cmd in xorriso unsquashfs guestfish grep sha256sum; do require_command "$cmd"; done

iso=${1:-"$BUILD_DIR/$OUTPUT_ISO_FILENAME"}
[[ -f "$iso" && -f "$iso.sha256" ]] || { echo "Missing ISO or checksum sidecar: $iso" >&2; exit 1; }
( cd "$(dirname "$iso")" && sha256sum -c "$(basename "$iso").sha256" )
xorriso -indev "$iso" -report_el_torito plain | grep -q 'El Torito boot images' || {
  echo 'No El Torito boot image found.' >&2; exit 1;
}
work=$(mktemp -d "${TMPDIR:-/tmp}/ol10-luks1-verify.XXXXXX")
trap 'rm -rf "$work"' EXIT
xorriso -osirrox on -indev "$iso" -extract "/$INSTALL_IMAGE_PATH" "$work/install.img"
unsquashfs -quiet -d "$work/squashfs" "$work/install.img"
rootfs=$(find "$work/squashfs" -type f -path '*/LiveOS/rootfs.img' -print -quit)
[[ -n "$rootfs" ]] || { echo 'Missing LiveOS/rootfs.img.' >&2; exit 1; }
guestfish --ro -a "$rootfs" run : mount-ro /dev/sda / : cat /etc/anaconda/anaconda.conf > "$work/anaconda.conf"
grep -qx 'luks_version = luks1' "$work/anaconda.conf"
printf 'Verified boot metadata and LUKS1-default Anaconda configuration in %s\n' "$iso"
