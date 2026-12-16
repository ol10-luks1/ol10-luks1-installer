#!/usr/bin/env bash
set -Eeuo pipefail
source "$(dirname "$0")/common.sh"
load_config
require_command curl
require_command sha256sum

iso=$(source_iso_path)
mkdir -p "$(dirname "$iso")"
if [[ ! -f "$iso" ]]; then
  curl --fail --location --continue-at - --output "$iso.part" "$SOURCE_ISO_URL"
  mv "$iso.part" "$iso"
fi
actual=$(sha256sum "$iso" | awk '{print $1}')
if [[ "$actual" != "$SOURCE_ISO_SHA256" ]]; then
  echo "Source ISO SHA-256 mismatch: expected $SOURCE_ISO_SHA256, got $actual" >&2
  exit 1
fi
printf 'Verified %s\n' "$iso"
