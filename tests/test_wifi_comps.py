#!/usr/bin/env python3
"""The remaster must mark laptop Wi-Fi packages mandatory in the Core group."""

import gzip
import hashlib
import importlib.util
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location(
    "patch_wifi_comps", ROOT / "scripts" / "patch-wifi-comps.py"
)
patch_wifi_comps = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(patch_wifi_comps)

COMPS = """<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE comps PUBLIC '-//Red Hat, Inc.//DTD Comps info//EN' 'comps.dtd'>
<comps>
  <group>
    <id>core</id>
    <name>Core</name>
    <packagelist>
      <packagereq type="mandatory">bash</packagereq>
      <packagereq type="default">linux-firmware</packagereq>
      <packagereq type="default">wpa_supplicant</packagereq>
    </packagelist>
  </group>
  <environment>
    <id>minimal-environment</id>
    <grouplist>
      <groupid>core</groupid>
    </grouplist>
  </environment>
</comps>
"""


def _names(text):
    root = ET.fromstring(text)
    found = {}
    for group in root.findall("group"):
        if group.findtext("id") != "core":
            continue
        for req in group.find("packagelist"):
            found[req.text] = req.get("type")
    return found


class WifiCompsTests(unittest.TestCase):
    def test_adds_only_packages_present_on_the_media(self):
        available = {
            "NetworkManager-wifi",
            "wpa_supplicant",
            "wireless-regdb",
            "kernel-uek-modules-wireless",
            "iwl7260-firmware",
        }
        updated, added = patch_wifi_comps.add_wifi_packages(COMPS, available)
        names = _names(updated)
        self.assertEqual(names["bash"], "mandatory")
        self.assertEqual(names["linux-firmware"], "default")
        for package in available:
            self.assertEqual(names[package], "mandatory")
        self.assertNotIn("iwlax2xx-firmware", names)
        self.assertCountEqual(added, available)
        again, added_again = patch_wifi_comps.add_wifi_packages(updated, available)
        self.assertEqual(added_again, [])
        self.assertEqual(_names(again), names)

    def test_repo_metadata_checksums_follow_the_patched_comps(self):
        with tempfile.TemporaryDirectory() as tmp:
            tree = Path(tmp)
            packages = tree / "BaseOS" / "Packages"
            repodata = tree / "BaseOS" / "repodata"
            packages.mkdir(parents=True)
            repodata.mkdir()
            for package in patch_wifi_comps.WIFI_PACKAGES:
                (packages / f"{package}-1-1.el10.noarch.rpm").write_bytes(b"rpm")
            raw = COMPS.encode()
            compressed = gzip.compress(raw)
            checksum = hashlib.sha256(compressed).hexdigest()
            open_checksum = hashlib.sha256(raw).hexdigest()
            comps_name = f"{checksum}-comps-BaseOS.x86_64.xml.gz"
            (repodata / comps_name).write_bytes(compressed)
            (repodata / "repomd.xml").write_text(
                f"""<?xml version="1.0" encoding="UTF-8"?>
<repomd xmlns="http://linux.duke.edu/metadata/repo" xmlns:rpm="http://linux.duke.edu/metadata/rpm">
  <revision>1</revision>
  <data type="primary">
    <checksum type="sha256">aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa</checksum>
    <location href="repodata/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa-primary.xml.gz"/>
    <timestamp>1</timestamp>
    <size>1</size>
  </data>
  <data type="group">
    <checksum type="sha256">{checksum}</checksum>
    <open-checksum type="sha256">{open_checksum}</open-checksum>
    <location href="repodata/{comps_name}"/>
    <timestamp>1</timestamp>
    <size>{len(compressed)}</size>
    <open-size>{len(raw)}</open-size>
  </data>
</repomd>
""",
                encoding="utf-8",
            )
            added = patch_wifi_comps.patch_tree(tree)
            self.assertEqual(added, list(patch_wifi_comps.WIFI_PACKAGES))
            repomd = ET.parse(repodata / "repomd.xml").getroot()
            ns = {"m": "http://linux.duke.edu/metadata/repo"}
            group = next(d for d in repomd.findall("m:data", ns) if d.get("type") == "group")
            href = group.find("m:location", ns).get("href")
            new_file = tree / "BaseOS" / href
            self.assertTrue(new_file.is_file())
            self.assertFalse((repodata / comps_name).exists())
            new_raw = gzip.decompress(new_file.read_bytes())
            self.assertEqual(
                group.find("m:checksum", ns).text,
                hashlib.sha256(new_file.read_bytes()).hexdigest(),
            )
            self.assertEqual(
                group.find("m:open-checksum", ns).text,
                hashlib.sha256(new_raw).hexdigest(),
            )
            names = _names(new_raw.decode())
            for package in patch_wifi_comps.WIFI_PACKAGES:
                self.assertEqual(names[package], "mandatory")
            primary = next(d for d in repomd.findall("m:data", ns) if d.get("type") == "primary")
            self.assertTrue(primary.find("m:location", ns).get("href").endswith("-primary.xml.gz"))
            second = patch_wifi_comps.patch_tree(tree)
            self.assertEqual(second, [])

    def test_build_stops_when_the_media_lacks_a_wifi_package(self):
        with tempfile.TemporaryDirectory() as tmp:
            tree = Path(tmp)
            packages = tree / "BaseOS" / "Packages"
            repodata = tree / "BaseOS" / "repodata"
            packages.mkdir(parents=True)
            repodata.mkdir()
            (packages / "bash-5.2.26-6.el10.x86_64.rpm").write_bytes(b"rpm")
            raw = COMPS.encode()
            (repodata / "comps.xml").write_bytes(raw)
            digest = hashlib.sha256(raw).hexdigest()
            (repodata / "repomd.xml").write_text(
                f"""<?xml version="1.0" encoding="UTF-8"?>
<repomd xmlns="http://linux.duke.edu/metadata/repo">
  <data type="group">
    <checksum type="sha256">{digest}</checksum>
    <open-checksum type="sha256">{digest}</open-checksum>
    <location href="repodata/comps.xml"/>
    <timestamp>1</timestamp>
    <size>{len(raw)}</size>
    <open-size>{len(raw)}</open-size>
  </data>
</repomd>
""",
                encoding="utf-8",
            )
            with self.assertRaises(SystemExit):
                patch_wifi_comps.patch_tree(tree)


if __name__ == "__main__":
    unittest.main()
