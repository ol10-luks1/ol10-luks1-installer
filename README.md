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

## Build

1. Copy `config/release.env.example` to `config/release.env`.
2. Pin `SOURCE_ISO_URL`, its Oracle-published SHA-256, filename, and desired output filename.
3. Install: `curl`, `xorriso`, `squashfs-tools`, `libguestfs-tools`, `file`, `sha256sum`, and `shellcheck`.
4. Run:

   ```bash
   make remaster
   make verify
   ```

`make remaster` verifies the original ISO before any extraction, changes only Anaconda's configuration in `images/install.img`, updates that image's `.treeinfo` checksum, and replays the source ISO boot configuration into a hybrid output ISO.

## Required release verification

Run the resulting media through QEMU with BIOS and UEFI firmware. Install to fresh disks using both graphical/manual encryption and `tests/ks-default-luks1.cfg`. In every installed guest, verify the encrypted block device with:

```bash
cryptsetup luksDump /dev/<encrypted-device>
```

It must report `Version: 1`, then unlock successfully through the initramfs after reboot.

## Support and security

LUKS1 exists for legacy interoperability. It has significant feature and lifecycle limitations compared with LUKS2. Each release needs a documented compatibility owner, a migration path, and retesting when Oracle releases a new OL10 update. Do not distribute this artifact as official Oracle media.
