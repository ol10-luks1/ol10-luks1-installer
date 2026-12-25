#!/usr/bin/env bash
set -Eeuo pipefail
source "$(dirname "$0")/common.sh"
load_config
for cmd in xorriso unsquashfs grep sha256sum sudo python3; do require_command "$cmd"; done

iso=${1:-"$BUILD_DIR/$OUTPUT_ISO_FILENAME"}
[[ -f "$iso" && -f "$iso.sha256" ]] || { echo "Missing ISO or checksum sidecar: $iso" >&2; exit 1; }
( cd "$(dirname "$iso")" && sha256sum -c "$(basename "$iso").sha256" )
el_torito=$(xorriso -indev "$iso" -report_el_torito plain 2>&1)
grep -q 'El Torito boot img :.*BIOS' <<<"$el_torito" || {
  echo 'No BIOS El Torito boot image found.' >&2; exit 1;
}
grep -q 'El Torito boot img :.*UEFI' <<<"$el_torito" || {
  echo 'No UEFI El Torito boot image found.' >&2; exit 1;
}
work=$(mktemp -d "${TMPDIR:-/tmp}/ol10-luks1-verify.XXXXXX")
trap 'sudo rm -rf "$work"' EXIT
xorriso -osirrox on -indev "$iso" -extract "/$INSTALL_IMAGE_PATH" "$work/install.img"
# The host policy rejects the installer image's SELinux labels. Verification
# only needs the Anaconda config file, so do not apply those labels.
sudo unsquashfs -quiet -d "$work/squashfs" -xattrs-exclude '^security\.selinux$' "$work/install.img"
sudo grep -qx 'luks_version = luks1' "$work/squashfs/etc/anaconda/anaconda.conf"
python3 "$(dirname "$0")/patch-wifi-comps.py" --verify-iso "$iso"
printf 'Verified boot metadata and LUKS1-default Anaconda configuration in %s\n' "$iso"
