# Oracle Linux 10 LUKS1-default installer

A reproducible remaster of a **pinned Oracle Linux 10 x86_64 full DVD** that changes Anaconda's default encryption format from LUKS2 to LUKS1.

## What changes

The installer runtime sets Anaconda's supported LUKS1 default. Stock OL10 defaults to LUKS2, and its GTK interface has no LUKS-version selector:

```ini
[Storage]
luks_version = luks1
```

The media's Core package group also installs laptop Wi-Fi support. Oracle Linux 10 leaves `kernel-uek-modules-wireless`, `NetworkManager-wifi`, and the Intel `iwl*-firmware` packages out of Core. Every environment installs Core, so without those packages the installed system has no wireless device and no network connection to download them. The packages are already on the full DVD. The remaster marks them mandatory in Core for BaseOS and AppStream. A Broadcom card that needs the proprietary `wl` driver needs a package from outside the Oracle media.

The project does not build an Oracle Linux distribution from source. It remasters a verified Oracle-provided full DVD. The output is a custom derivative and has its own checksum; it is not an Oracle-signed ISO.

## Oracle Linux 10 Update 3 source

The selected source is `OracleLinux-R10-U3-x86_64-dvd.iso` from:

`https://yum.oracle.com/ISOS/OracleLinux/OL10/u3/x86_64/OracleLinux-R10-U3-x86_64-dvd.iso`

Oracle's ISO location does not expose a SHA-256 sidecar or checksum manifest. Before building, download the source over HTTPS, calculate its SHA-256 locally, record that digest in `config/ol10-u3.env`, and commit the pin with the build evidence. This proves repeatability from the recorded byte sequence. It does not substitute for a publisher-provided detached checksum or signature.

## Download

Download the custom Oracle Linux 10 Update 3 installer with a LUKS1-default encryption configuration:

[Download `OracleLinux-R10-U3-x86_64-luks1.iso`](https://objectstorage.ap-mumbai-1.oraclecloud.com/p/Hy-_RU4G4GUBYe6WjZvhdzwyM4a4H8DCcTHN9FeLdntIDwA_wnH0qTOSGWFZP3vE/n/bmoevmk64cq7/b/ol10-luks1-releases/o/OracleLinux-R10-U3-x86_64-luks1.iso)

The download link is read-only, scoped to this ISO, and expires on 17 December 2036. It supports resumable downloads.

Verify the downloaded ISO before use:

```bash
sha256sum OracleLinux-R10-U3-x86_64-luks1.iso
```

Expected SHA-256:

```text
cd8d2a6b5001b508dbdc20eac1db0ad732d17c6a9c7c1c4cf631a022d6ba2816
```

## Build

1. Copy `config/ol10-u3.env` to `config/release.env`.
2. Replace `SOURCE_ISO_SHA256=UNPINNED` with the locally calculated source digest.
3. Install: `curl`, `xorriso`, `squashfs-tools`, `util-linux` (`mount` and `umount`), `file`, `sha256sum`, `sudo`, `shellcheck`, `python3`, and `zstd`.
4. Run:

   ```bash
   make remaster
   make verify
   ```

`make remaster` verifies the original ISO before any extraction, changes Anaconda's configuration in the direct-SquashFS `images/install.img` runtime used by OL10 U3, marks the Wi-Fi packages mandatory in the Core comps group, updates that image's `.treeinfo` checksum and the comps checksums in `repomd.xml`, and replays the source ISO boot configuration into a hybrid output ISO.

## Required release verification

Run the resulting media through QEMU with BIOS and UEFI firmware. Install to fresh disks using both graphical/manual encryption and `tests/ks-default-luks1.cfg`. In every installed guest, verify the encrypted block device with:

```bash
cryptsetup luksDump /dev/<encrypted-device>
```

It must report `Version: 1`, then unlock successfully through the initramfs after reboot.

## Support and security

LUKS1 exists for legacy interoperability. It has significant feature and lifecycle limitations compared with LUKS2. Each release needs a documented compatibility owner, a migration path, and retesting when Oracle releases a new OL10 update. Do not distribute this artifact as official Oracle media.
