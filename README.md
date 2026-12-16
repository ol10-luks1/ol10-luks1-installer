# Oracle Linux 10 LUKS1-default installer

A reproducible remaster of a **pinned Oracle Linux 10 x86_64 full DVD** that changes Anaconda's default encryption format from LUKS2 to LUKS1.

## What changes

The only intentional installer-runtime configuration change is:

```ini
[Storage]
luks_version = luks1
```

RHEL 10 / Oracle Linux 10 Anaconda already supports LUKS1. Its stock configuration defaults to LUKS2 and its GTK interface has no LUKS-version selector. This project sets the supported default while retaining the normal graphical encryption workflow.

The project does not build an Oracle Linux distribution from source. It remasters a verified Oracle-provided full DVD. The output is a custom derivative and has its own checksum; it is not an Oracle-signed ISO.

## Oracle Linux 10 Update 3 source

The selected source is `OracleLinux-R10-U3-x86_64-dvd.iso` from:

`https://yum.oracle.com/ISOS/OracleLinux/OL10/u3/x86_64/OracleLinux-R10-U3-x86_64-dvd.iso`

Oracle's ISO location does not expose a SHA-256 sidecar or checksum manifest. Before building, download the source over HTTPS, calculate its SHA-256 locally, record that digest in `config/ol10-u3.env`, and commit the pin with the build evidence. This proves repeatability from the recorded byte sequence. It does not substitute for a publisher-provided detached checksum or signature.

## Build

1. Copy `config/ol10-u3.env` to `config/release.env`.
2. Replace `SOURCE_ISO_SHA256=UNPINNED` with the locally calculated source digest.
3. Install: `curl`, `xorriso`, `squashfs-tools`, `util-linux` (`mount` and `umount`), `file`, `sha256sum`, `sudo`, and `shellcheck`.
4. Run:

   ```bash
   make remaster
   make verify
   ```

`make remaster` verifies the original ISO before any extraction, changes only Anaconda's configuration in the direct-SquashFS `images/install.img` runtime used by OL10 U3, updates that image's `.treeinfo` checksum, and replays the source ISO boot configuration into a hybrid output ISO.

## Required release verification

Run the resulting media through QEMU with BIOS and UEFI firmware. Install to fresh disks using both graphical/manual encryption and `tests/ks-default-luks1.cfg`. In every installed guest, verify the encrypted block device with:

```bash
cryptsetup luksDump /dev/<encrypted-device>
```

It must report `Version: 1`, then unlock successfully through the initramfs after reboot.

## Support and security

LUKS1 exists for legacy interoperability. It has significant feature and lifecycle limitations compared with LUKS2. Each release needs a documented compatibility owner, a migration path, and retesting when Oracle releases a new OL10 update. Do not distribute this artifact as official Oracle media.
