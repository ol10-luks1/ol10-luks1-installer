#!/usr/bin/env bash
# Extracts a verified DVD, patches Anaconda's runtime, updates metadata, and replays its boot setup.
set -Eeuo pipefail
source "$(dirname "$0")/common.sh"
load_config
for cmd in xorriso sha256sum awk sed sudo python3; do require_command "$cmd"; done

source_iso=$(source_iso_path)
tree=$(iso_tree_path)
output="$BUILD_DIR/$OUTPUT_ISO_FILENAME"
[[ -f "$source_iso" ]] || { echo "Missing verified source ISO: $source_iso" >&2; exit 1; }
# ISO extraction preserves root ownership and SELinux attributes. Remove a prior
# tree as root and extract as root so a repeat build can cleanly overwrite it.
sudo rm -rf "$tree"
sudo mkdir -p "$tree"
sudo xorriso -osirrox on -indev "$source_iso" -extract / "$tree"
sudo chown -R "$(id -u):$(id -g)" "$tree"
# ISO9660 extraction restores read-only modes. The comps rewrite replaces
# files under repodata and rewrites repomd.xml.
chmod -R u+w "$tree"
# Core is installed for every environment. Oracle Linux 10 leaves the UEK
# wireless modules and Intel firmware out of that group, so a laptop install
# has no Wi-Fi and no network to fetch the packages afterwards.
python3 "$(dirname "$0")/patch-wifi-comps.py" "$tree"

original="$tree/$INSTALL_IMAGE_PATH"
[[ -f "$original" ]] || { echo "Missing installer image at $INSTALL_IMAGE_PATH" >&2; exit 1; }
"$(dirname "$0")/patch-install-image.sh" "$original" "$(patched_install_image_path)"
install_sha=$(sha256sum "$(patched_install_image_path)" | awk '{print $1}')
install_size=$(stat -c '%s' "$(patched_install_image_path)")
# ISO extraction preserves source permissions, so replace changed files with
# sudo while retaining the source tree's ownership and mode metadata.
sudo cp "$(patched_install_image_path)" "$original"

# Include the non-secret automated smoke-test recipe in the media. It omits a
# LUKS-version flag specifically so the installer configuration is exercised.
sudo mkdir -p "$tree/ks"
sudo cp "$PROJECT_ROOT/tests/ks-default-luks1.cfg" "$tree/ks/ks-default-luks1.cfg"

# .treeinfo records checksums as "path = sha256:<digest>". Stop if its expected
# entry is absent, so a layout or metadata-format change cannot produce a stale tree.
treeinfo="$tree/.treeinfo"
[[ -f "$treeinfo" ]] || { echo 'Missing .treeinfo.' >&2; exit 1; }
grep -q "^${INSTALL_IMAGE_PATH} = sha256:" "$treeinfo" || {
  echo "No checksum entry for $INSTALL_IMAGE_PATH in .treeinfo." >&2; exit 1;
}
sudo sed -i "s|^${INSTALL_IMAGE_PATH} = sha256:.*|${INSTALL_IMAGE_PATH} = sha256:${install_sha}|" "$treeinfo"

mkdir -p "$BUILD_DIR"
rm -f "$output"
# Replay boot metadata before replacing the ISO tree. xorriso needs this order
# to bind the recovered El Torito images to files in the new mapped tree.
xorriso -indev "$source_iso" -outdev "$output" -boot_image any replay -map "$tree" / -commit -end
printf '%s  %s\n' "$(sha256sum "$output" | awk '{print $1}')" "$(basename "$output")" > "$output.sha256"
printf '{"source_iso_sha256":"%s","installer_image_path":"%s","installer_image_sha256":"%s","installer_image_size":%s}\n' \
  "$SOURCE_ISO_SHA256" "$INSTALL_IMAGE_PATH" "$install_sha" "$install_size" > "$output.manifest.json"
printf 'Created %s\n' "$output"
