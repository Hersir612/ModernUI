# SPDX-License-Identifier: GPL-3.0-or-later
"""Verify the comparison inputs offline, without a checkout of the AAS sources."""

import hashlib
import json
from pathlib import Path
import shutil
import tempfile
import unittest

import aouieditor as profiler


class ProfileFixtures(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.tmp = Path(work.name)
        self.source = Path(__file__).with_name("fixtures")

    def test_pinned_inputs_and_scene_sizes(self):
        inputs = self.tmp / "inputs"
        hashes = profiler.snapshot_inputs(self.source, inputs)
        manifest = (self.source / "SHA256SUMS").read_text().splitlines()
        entries = [line.split() for line in manifest]
        self.assertCountEqual(
            [name for _, name in entries],
            ["world_default.json", "world_raid.json", "scenario_raidboss.json"],
        )
        for digest, name in entries:
            self.assertEqual(hashes[name], digest)
        raid = json.loads((inputs / "raid.json").read_text())
        self.assertEqual([len(g) for g in raid["raid"]], [5, 6, 6, 6])
        solo = json.loads((inputs / "solo.json").read_text())
        self.assertFalse({"group", "target", "pet"}.intersection(solo))
        self.assertTrue(json.loads((inputs / "world_default.json").read_text())["group"])
        for name, digest in hashes.items():
            self.assertEqual(hashlib.sha256((inputs / name).read_bytes()).hexdigest(), digest)

    def test_external_inputs_are_frozen_for_both_addons(self):
        external = self.tmp / "external"
        shutil.copytree(self.source, external)
        scenario = external / "scenario_raidboss.json"
        scenario.write_text('{"steps":[]}')
        inputs = self.tmp / "inputs"
        hashes = profiler.snapshot_inputs(external, inputs)
        scenario.write_text('{"steps":[{}]}')
        self.assertEqual(hashes[scenario.name], hashlib.sha256(b'{"steps":[]}').hexdigest())
        addon = self.tmp / "addon"
        (addon / "Scripts").mkdir(parents=True)
        for side in ("before", "after"):
            flags = profiler.prepare(addon, self.tmp / side, "raid", inputs)
            self.assertEqual(flags, ["--fixture", str(inputs / "raid.json"),
                                     "--scenario", str(inputs / scenario.name)])
            self.assertEqual((inputs / scenario.name).read_text(), '{"steps":[]}')

    def test_missing_scenario_is_reported(self):
        with self.assertRaisesRegex(FileNotFoundError, "world_default.json"):
            profiler.snapshot_inputs(self.tmp / "absent", self.tmp / "inputs")


if __name__ == "__main__":
    unittest.main()
