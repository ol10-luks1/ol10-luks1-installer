#!/usr/bin/env bash
# Extracts a verified DVD, patches Anaconda's runtime, updates metadata, and replays its boot setup.
set -Eeuo pipefail
source "$(dirname "$0")/common.sh"
load_config
for cmd in xorriso sha256sum awk sed; do require_command "$cmd"; done

source_iso=$(source_iso_path)
tree=$(iso_tree_path)
output="$BUILD_DIR/$OUTPUT_ISO_FILENAME"
[[ -f "$source_iso" ]] || { echo "Missing verified source ISO: $source_iso" >&2; exit 1; }
rm -rf "$tree"
mkdir -p "$tree"
xorriso -osirrox on -indev "$source_iso" -extract / "$tree"

original="$tree/$INSTALL_IMAGE_PATH"
[[ -f "$original" ]] || { echo "Missing installer image at $INSTALL_IMAGE_PATH" >&2; exit 1; }
"$(dirname "$0")/patch-install-image.sh" "$original" "$(patched_install_image_path)"
install_sha=$(sha256sum "$(patched_install_image_path)" | awk '{print $1}')
install_size=$(stat -c '%s' "$(patched_install_image_path)")
cp "$(patched_install_image_path)" "$original"

# .treeinfo records checksums as "path = sha256:<digest>". Stop if its expected
# entry is absent, so a layout or metadata-format change cannot produce a stale tree.
treeinfo="$tree/.treeinfo"
[[ -f "$treeinfo" ]] || { echo 'Missing .treeinfo.' >&2; exit 1; }
grep -q "^${INSTALL_IMAGE_PATH} = sha256:" "$treeinfo" || {
  echo "No checksum entry for $INSTALL_IMAGE_PATH in .treeinfo." >&2; exit 1;
}
sed -i "s|^${INSTALL_IMAGE_PATH} = sha256:.*|${INSTALL_IMAGE_PATH} = sha256:${install_sha}|" "$treeinfo"

mkdir -p "$BUILD_DIR"
rm -f "$output"
# Replay the original ISO's El Torito and hybrid boot configuration while mapping
# the modified extracted tree into the new ISO.
xorriso -indev "$source_iso" -outdev "$output" -map "$tree" / -boot_image any replay -commit -end
printf '%s  %s\n' "$(sha256sum "$output" | awk '{print $1}')" "$(basename "$output")" > "$output.sha256"
printf '{"source_iso_sha256":"%s","installer_image_path":"%s","installer_image_sha256":"%s","installer_image_size":%s}\n' \
  "$SOURCE_ISO_SHA256" "$INSTALL_IMAGE_PATH" "$install_sha" "$install_size" > "$output.manifest.json"
printf 'Created %s\n' "$output"
