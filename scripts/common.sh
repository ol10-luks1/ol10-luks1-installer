#!/usr/bin/env bash
set -Eeuo pipefail

PROJECT_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
CONFIG_FILE=${CONFIG_FILE:-"$PROJECT_ROOT/config/release.env"}
BUILD_DIR=${BUILD_DIR:-"$PROJECT_ROOT/build"}

require_command() {
  command -v "$1" >/dev/null 2>&1 || {
    echo "Required command not found: $1" >&2
    exit 1
  }
}

load_config() {
  [[ -f "$CONFIG_FILE" ]] || {
    echo "Missing $CONFIG_FILE. Copy config/release.env.example and pin an Oracle-published ISO checksum." >&2
    exit 1
  }
  # shellcheck disable=SC1090
  source "$CONFIG_FILE"
  : "${SOURCE_ISO_URL:?SOURCE_ISO_URL is required}"
  : "${SOURCE_ISO_SHA256:?SOURCE_ISO_SHA256 is required}"
  [[ "$SOURCE_ISO_SHA256" != "UNPINNED" ]] || {
    echo "SOURCE_ISO_SHA256 is unpinned. Record the downloaded source digest before building." >&2
    exit 1
  }
  [[ "$SOURCE_ISO_SHA256" =~ ^[[:xdigit:]]{64}$ ]] || {
    echo "SOURCE_ISO_SHA256 must contain exactly 64 hexadecimal characters." >&2
    exit 1
  }
  : "${SOURCE_ISO_FILENAME:?SOURCE_ISO_FILENAME is required}"
  : "${OUTPUT_ISO_FILENAME:?OUTPUT_ISO_FILENAME is required}"
  : "${INSTALL_IMAGE_PATH:=images/install.img}"
}

source_iso_path() { printf '%s/source/%s\n' "$BUILD_DIR" "$SOURCE_ISO_FILENAME"; }
iso_tree_path() { printf '%s/iso-tree\n' "$BUILD_DIR"; }
patched_install_image_path() { printf '%s/patched-install.img\n' "$BUILD_DIR"; }
