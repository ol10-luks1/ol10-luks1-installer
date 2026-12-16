#!/usr/bin/env bash
set -Eeuo pipefail
crypt_device=${1:?Usage: assert-luks-version.sh /dev/<encrypted-device>}
actual=$(cryptsetup luksDump "$crypt_device" | awk -F: '/^Version:/ {gsub(/ /, "", $2); print $2; exit}')
[[ "$actual" == 1 ]] || { echo "Expected LUKS version 1, got: ${actual:-unknown}" >&2; exit 1; }
printf 'Verified LUKS version 1 on %s\n' "$crypt_device"
