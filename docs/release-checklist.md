# Release checklist

- [ ] Pin the Oracle Linux 10 x86_64 full-DVD URL and SHA-256 in `config/release.env`.
- [ ] Preserve the publisher-provided checksum or signature when Oracle provides one. The OL10 U3 ISO location currently exposes neither a checksum sidecar nor a manifest; record this limitation and the locally calculated source digest in the release notes.
- [ ] Review the source ISO provenance and record its release date and installer RPM NVRs in the release notes.
- [x] Run `make remaster` and `make verify` using the recorded OL10 U3 source digest.
- [x] Verify the output checksum, BIOS and UEFI El Torito entries, and embedded `luks_version = luks1` configuration.
- [ ] Boot the ISO with legacy BIOS and OVMF UEFI firmware.
- [ ] Complete an encrypted installation with `tests/ks-default-luks1.cfg` and one through the graphical path.
- [ ] Run `cryptsetup luksDump` in both installed guests and archive proof that each reports `Version: 1`.
- [ ] Confirm encrypted root unlocks after reboot and confirm an unencrypted install still succeeds.
- [ ] On an installed system with no extra repositories, confirm `rpm -q NetworkManager-wifi kernel-uek-modules-wireless iwl7260-firmware iwlax2xx-firmware` succeeds.
- [ ] Publish the ISO, checksum, manifest, QEMU/Anaconda logs, and support statement to approved artifact storage.
- [ ] Clearly mark the release as custom media based on the recorded Oracle Linux source DVD.
