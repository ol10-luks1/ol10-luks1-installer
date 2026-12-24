#!/usr/bin/env python3
"""Mark laptop Wi-Fi packages mandatory in every Core comps group."""

import gzip
import hashlib
import lzma
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

# Oracle Linux 10 keeps Intel firmware and the UEK wireless modules out of the
# default install. Every environment installs the Core group, so making these
# mandatory there covers graphical, server, and minimal installs from the DVD.
WIFI_PACKAGES = (
    "NetworkManager-wifi",
    "wpa_supplicant",
    "wireless-regdb",
    "kernel-uek-modules-wireless",
    "iwl100-firmware",
    "iwl1000-firmware",
    "iwl105-firmware",
    "iwl135-firmware",
    "iwl2000-firmware",
    "iwl2030-firmware",
    "iwl3160-firmware",
    "iwl3945-firmware",
    "iwl4965-firmware",
    "iwl5000-firmware",
    "iwl5150-firmware",
    "iwl6000-firmware",
    "iwl6000g2a-firmware",
    "iwl6000g2b-firmware",
    "iwl6050-firmware",
    "iwl7260-firmware",
    "iwlax2xx-firmware",
)


def rpm_package_name(filename):
    base = filename[:-4] if filename.endswith(".rpm") else filename
    base = base.rsplit(".", 1)[0]
    name, _version, _release = base.rsplit("-", 2)
    return name


def package_names_on_media(tree):
    names = set()
    for rpm in Path(tree).rglob("*.rpm"):
        if rpm.parent.name == "Packages":
            names.add(rpm_package_name(rpm.name))
    return names


def add_wifi_packages(comps_text, available):
    """Return comps text and the Wi-Fi package names newly made mandatory."""
    marker = "<id>core</id>"
    id_pos = comps_text.find(marker)
    if id_pos < 0:
        raise SystemExit("comps has no core group")
    list_start = comps_text.find("<packagelist>", id_pos)
    list_end = comps_text.find("</packagelist>", list_start)
    if list_start < 0 or list_end < 0:
        raise SystemExit("core group has no packagelist")
    block = comps_text[list_start:list_end]
    indent = "      "
    for line in block.splitlines():
        stripped = line.lstrip(" ")
        if stripped.startswith("<packagereq "):
            indent = line[: len(line) - len(stripped)]
            break
    added = []
    for package in WIFI_PACKAGES:
        if package not in available:
            continue
        mandatory = f'<packagereq type="mandatory">{package}</packagereq>'
        existing = re.search(
            rf'<packagereq type="[^"]+">{re.escape(package)}</packagereq>',
            block,
        )
        if existing and existing.group(0) == mandatory:
            continue
        if existing:
            block = block.replace(existing.group(0), mandatory, 1)
        else:
            body = block.rstrip(" \t")
            trailing = block[len(body) :]
            if not body.endswith("\n"):
                body += "\n"
            body += f"{indent}{mandatory}\n"
            block = body + trailing
        added.append(package)
    if not added:
        return comps_text, []
    return comps_text[:list_start] + block + comps_text[list_end:], added


def _load_bytes(path):
    data = path.read_bytes()
    name = path.name
    if name.endswith(".gz"):
        return gzip.decompress(data)
    if name.endswith(".xz"):
        return lzma.decompress(data)
    if name.endswith(".zst"):
        if shutil.which("zstd") is None:
            raise SystemExit("Required command not found: zstd")
        return subprocess.check_output(["zstd", "-d", "-c", "-q", str(path)])
    return data


def _compress_bytes(raw, filename):
    if filename.endswith(".gz"):
        return gzip.compress(raw)
    if filename.endswith(".xz"):
        return lzma.compress(raw)
    if filename.endswith(".zst"):
        if shutil.which("zstd") is None:
            raise SystemExit("Required command not found: zstd")
        return subprocess.check_output(["zstd", "-c", "-q"], input=raw)
    return raw


def _group_href(repomd_text):
    match = re.search(
        r'<data type="group">.*?<location href="([^"]+)"',
        repomd_text,
        re.S,
    )
    if not match:
        return None
    return match.group(1)


def _rename_href(href, checksum):
    prefix, name = href.rsplit("/", 1)
    old_hash, separator, rest = name.partition("-")
    if separator and len(old_hash) == 64 and all(c in "0123456789abcdef" for c in old_hash):
        name = f"{checksum}-{rest}"
    else:
        name = f"{checksum}-{name}"
    return f"{prefix}/{name}"


def _replace_tag(block, tag, value):
    pattern = rf"(<{tag}(?:\s[^>]*)?>)(.*?)(</{tag}>)"
    updated, count = re.subn(pattern, rf"\g<1>{value}\g<3>", block, count=1, flags=re.S)
    if count != 1:
        raise SystemExit(f"repomd group entry has no {tag}")
    return updated


def _update_group_entry(repomd_text, checksum, open_checksum, href, size, open_size):
    match = re.search(r'(<data type="group">)(.*?)(</data>)', repomd_text, re.S)
    if not match:
        raise SystemExit("repomd.xml has no group metadata")
    block = match.group(2)
    block = _replace_tag(block, "checksum", checksum)
    block = _replace_tag(block, "open-checksum", open_checksum)
    block, count = re.subn(
        r'(<location\s[^>]*href=")[^"]*(")',
        rf"\g<1>{href}\g<2>",
        block,
        count=1,
    )
    if count != 1:
        raise SystemExit("repomd group entry has no location")
    block = _replace_tag(block, "size", str(size))
    block = _replace_tag(block, "open-size", str(open_size))
    return repomd_text[: match.start(2)] + block + repomd_text[match.end(2) :]


def _patch_repo(repomd_path, available):
    repomd_text = repomd_path.read_text(encoding="utf-8")
    href = _group_href(repomd_text)
    if href is None:
        return None
    repo_root = repomd_path.parent.parent
    comps_path = repo_root / href
    if not comps_path.is_file():
        raise SystemExit(f"comps file from repomd is missing: {comps_path}")
    comps_text = _load_bytes(comps_path).decode("utf-8")
    if "<id>core</id>" not in comps_text:
        return None
    updated, added = add_wifi_packages(comps_text, available)
    if not added:
        return []
    raw = updated.encode("utf-8")
    compressed = _compress_bytes(raw, comps_path.name)
    checksum = hashlib.sha256(compressed).hexdigest()
    open_checksum = hashlib.sha256(raw).hexdigest()
    new_href = _rename_href(href, checksum)
    new_path = repo_root / new_href
    new_path.parent.mkdir(parents=True, exist_ok=True)
    new_path.write_bytes(compressed)
    if new_path != comps_path:
        comps_path.unlink()
    repomd_path.write_text(
        _update_group_entry(
            repomd_text,
            checksum,
            open_checksum,
            new_href,
            len(compressed),
            len(raw),
        ),
        encoding="utf-8",
    )
    return added


def patch_tree(tree):
    tree = Path(tree)
    available = package_names_on_media(tree)
    missing = [package for package in WIFI_PACKAGES if package not in available]
    if missing:
        raise SystemExit(
            "Install media is missing Wi-Fi packages: " + ", ".join(missing)
        )
    added = []
    saw_core = False
    for repomd_path in sorted(tree.rglob("repomd.xml")):
        result = _patch_repo(repomd_path, available)
        if result is None:
            continue
        saw_core = True
        for package in result:
            if package not in added:
                added.append(package)
    if not saw_core:
        raise SystemExit("No comps core group found on the install media")
    return added


def _extract(iso, source, dest):
    dest.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(
        [
            "xorriso",
            "-osirrox",
            "on",
            "-indev",
            str(iso),
            "-extract",
            source,
            str(dest),
        ],
        check=True,
        stdout=subprocess.DEVNULL,
    )


def verify_iso(iso):
    iso = Path(iso)
    if not iso.is_file():
        raise SystemExit(f"ISO not found: {iso}")
    with tempfile.TemporaryDirectory(prefix="ol10-wifi-") as tmp:
        root = Path(tmp)
        checked = False
        for repo in ("BaseOS", "AppStream"):
            repomd_path = root / repo / "repomd.xml"
            _extract(iso, f"/{repo}/repodata/repomd.xml", repomd_path)
            href = _group_href(repomd_path.read_text(encoding="utf-8"))
            if href is None:
                continue
            comps_path = root / repo / Path(href).name
            _extract(iso, f"/{repo}/{href}", comps_path)
            comps_text = _load_bytes(comps_path).decode("utf-8")
            if "<id>core</id>" not in comps_text:
                continue
            checked = True
            missing = []
            for package in WIFI_PACKAGES:
                if f'<packagereq type="mandatory">{package}</packagereq>' not in comps_text:
                    missing.append(package)
            if missing:
                raise SystemExit(
                    f"{repo} Core group is missing Wi-Fi packages: " + ", ".join(missing)
                )
        if not checked:
            raise SystemExit("No comps core group found in the ISO")
    print(f"Verified Wi-Fi packages are mandatory in the Core group of {iso}")


def main(argv):
    if len(argv) == 3 and argv[1] == "--verify-iso":
        verify_iso(argv[2])
        return
    if len(argv) != 2:
        raise SystemExit(f"Usage: {argv[0]} ISO_TREE | --verify-iso ISO")
    added = patch_tree(argv[1])
    if added:
        print("Marked Wi-Fi packages mandatory in Core:")
        for package in added:
            print(f"  {package}")
    else:
        print("Wi-Fi packages were already mandatory in Core.")


if __name__ == "__main__":
    main(sys.argv)
