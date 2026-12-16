# Release checklist

- [ ] Pin the Oracle Linux 10 x86_64 full-DVD URL and published SHA-256 in `config/release.env`.
- [ ] Review the source ISO provenance and record its release date and installer RPM NVRs in the release notes.
- [ ] Run `make remaster` and `make verify` in a clean build environment.
- [ ] Boot the ISO with legacy BIOS and OVMF UEFI firmware.
- [ ] Complete an encrypted installation with `tests/ks-default-luks1.cfg` and one through the graphical path.
- [ ] Run `cryptsetup luksDump` in both installed guests and archive proof that each reports `Version: 1`.
- [ ] Confirm encrypted root unlocks after reboot and confirm an unencrypted install still succeeds.
- [ ] Publish the ISO, checksum, manifest, QEMU/Anaconda logs, and support statement to approved artifact storage.
- [ ] Clearly mark the release as custom media based on the recorded Oracle Linux source DVD.
