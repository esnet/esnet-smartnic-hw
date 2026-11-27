"""Exercise patch staging and PDI packaging without Xilinx tools."""

import importlib.util
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

REPO = Path(__file__).resolve().parents[3]
SPEC = importlib.util.spec_from_file_location("prepare_aved", REPO / "scripts/versal/prepare_aved.py")
PREPARE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(PREPARE)


class PrepareAvedTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="aved-patches-")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.source = self.root / "src/xilinx/aved"
        self.patches = self.root / "src/xilinx/alveo/versal/fw/patches"
        self.output = self.root / "out/aved"
        self.source.mkdir(parents=True)
        self.patches.mkdir(parents=True)
        self.git("init", "--quiet")
        self.write("fw/AMC/publisher.txt", "upstream\n")
        self.write("hw/test/fpt/pdi_combine.bif", "all: {}\n")
        self.write("hw/test/build_all.sh", '''#!/usr/bin/env bash
set -euo pipefail
# Step HW
exit 99
# Step FW
test "$(cat ../../fw/AMC/publisher.txt)" = patched
test -f ../../fw/AMC/new.txt
git rev-parse HEAD > build/firmware-revision.txt
printf combined > test.pdi
printf nofpt > build/test_nofpt.pdi
''')
        self.git("add", ".")
        self.git("-c", "user.name=Test", "-c", "user.email=test@example.org",
                 "commit", "--quiet", "-m", "Upstream fixture")
        self.revision = self.git("rev-parse", "HEAD").stdout.strip()
        self.write("fw/AMC/publisher.txt", "patched\n")
        self.write("fw/AMC/new.txt", "new firmware source\n")
        self.git("add", ".")
        patch = self.git("diff", "--binary", "HEAD").stdout
        (self.patches / "0001.patch").write_text(patch)
        (self.patches / "series").write_text("# Firmware\n0001.patch\n")
        self.git("reset", "--hard", "HEAD")
        self.write("fw/AMC/build/stale.elf", "untracked output\n")

    def git(self, *args):
        return subprocess.run(["git", "-C", str(self.source), *args],
                              check=True, text=True, capture_output=True)

    def write(self, name, text):
        path = self.source / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)

    def prepare(self):
        PREPARE.prepare(self.source, self.output, self.patches, "test")

    def test_stages_only_sources_and_reapplies_cleanly(self):
        self.prepare()
        self.assertEqual((self.output / "fw/AMC/publisher.txt").read_text(), "patched\n")
        self.assertTrue((self.output / "fw/AMC/new.txt").is_file())
        self.assertFalse((self.output / "fw/AMC/build/stale.elf").exists())
        manifest = json.loads((self.output / PREPARE.MARKER).read_text())
        self.assertEqual(manifest["upstream_revision"], self.revision)
        self.assertEqual(len(manifest["patches"][0]["sha256"]), 64)
        (self.output / "old-output").touch()
        self.prepare()
        self.assertFalse((self.output / "old-output").exists())
        self.assertEqual(self.git("status", "--porcelain", "--untracked-files=no").stdout, "")

    def test_failed_patch_preserves_previous_stage(self):
        self.prepare()
        (self.patches / "0001.patch").write_text("invalid patch\n")
        with self.assertRaises(subprocess.CalledProcessError):
            self.prepare()
        self.assertEqual((self.output / "fw/AMC/publisher.txt").read_text(), "patched\n")

    def test_refuses_dirty_upstream_and_unowned_output(self):
        self.write("fw/AMC/publisher.txt", "local edit\n")
        with self.assertRaises(subprocess.CalledProcessError):
            self.prepare()
        self.git("restore", "fw/AMC/publisher.txt")
        self.output.mkdir(parents=True)
        with self.assertRaises(ValueError):
            self.prepare()

    def test_series_order_and_invalid_names(self):
        self.prepare()
        # Second patch depends on the first patch's modified content.
        (self.patches / "0002.patch").write_text(
            "diff --git a/fw/AMC/publisher.txt b/fw/AMC/publisher.txt\n"
            "--- a/fw/AMC/publisher.txt\n+++ b/fw/AMC/publisher.txt\n"
            "@@ -1 +1 @@\n-patched\n+second\n")
        (self.patches / "series").write_text("0001.patch\n0002.patch\n")
        self.prepare()
        self.assertEqual((self.output / "fw/AMC/publisher.txt").read_text(), "second\n")
        (self.patches / "series").write_text("../outside.patch\n")
        with self.assertRaises(ValueError):
            self.prepare()

    def test_pdi_flow_builds_from_patched_copy_and_preserves_upstream(self):
        out = self.root / "out"
        out.mkdir()
        (out / "esnet_smartnic.pdi").write_text("hardware\n")
        (out / "esnet_smartnic.xsa").write_text("handoff\n")
        toolchain = self.root / "vitis/gnu/armr5/lin/gcc-arm-none-eabi/bin"
        toolchain.mkdir(parents=True)
        env = os.environ.copy()
        env["XILINX_VITIS"] = str(self.root / "vitis")
        subprocess.run(["bash", str(REPO / "scripts/versal/build_pdi.sh"),
                        "-p", str(self.root), "-o", str(out), "-d", "test"],
                       check=True, capture_output=True, text=True, env=env)
        self.assertEqual((out / "esnet_smartnic_app.pdi").read_text(), "combined")
        self.assertEqual((out / "esnet_smartnic_nofpt.pdi").read_text(), "nofpt")
        self.assertEqual((out / "aved/hw/test/build/firmware-revision.txt").read_text().strip(), self.revision)
        self.assertEqual((self.source / "fw/AMC/publisher.txt").read_text(), "upstream\n")
        self.assertFalse((self.source / "hw/test/build").exists())


if __name__ == "__main__":
    unittest.main()
