#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Compare two ModernUI folders with one AOUIEditor-qt build. No client required."""

import argparse
import json
import os
from pathlib import Path
import shutil
import statistics
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]
SCENES = ("solo", "party", "raid", "details", "preview", "all")
FRAMES = 2000


def fixtures(resources, tmp):
    def load(name):
        return json.loads((resources / name).read_text(encoding="utf-8"))

    solo = load("world_default.json")
    for key in ("group", "pet", "target"):
        solo.pop(key, None)
    (tmp / "solo.json").write_text(json.dumps(solo))
    raid = load("world_raid.json")
    # AOUIEditor ships 25 players. The avatar is implicit in subgroup 1.
    members = [member for group in raid["raid"] for member in group][:23]
    raid["raid"] = [members[:5], members[5:11], members[11:17], members[17:]]
    (tmp / "raid.json").write_text(json.dumps(raid))


def prepare(source, dest, scene, resources):
    shutil.copytree(source, dest)
    tmp = dest.parent
    fixture = tmp / "solo.json"
    scenario = []
    setup = []
    if scene == "party":
        fixture = resources / "world_default.json"
    if scene in ("raid", "details"):
        fixture = tmp / "raid.json"
        scenario = ["--scenario", str(resources / "scenario_raidboss.json")]
    if scene in ("details", "preview", "all"):
        setup += [
            "settings.groupFrameDetails = true",
            "settings.groupFrameHP = true",
            "settings.groupFrameMana = true",
            "settings.groupAuraTimers = true",
            "settings.groupFrameArrow = true",
            "settings.groupFrameDistance = true",
            "settings.groupRaidWidth = 160",
            "applyAllRefresh()",
        ]
    if scene in ("preview", "all"):
        setup.append('muiTestCommand("raid")')
        if scene == "all":
            setup.append('for _,key in ipairs({"player","target","pet","tot","cast","buffs","auras",'
                         '"class","bard","exp","rep","spark","nameplates"}) do muiTestCommand(key) end')
        setup.append("assert(muiTest and muiTest.raid and wtRaidGroup:IsVisible())")
    elif scene in ("raid", "details"):
        setup.append("for i=1,24 do assert(raidMembers[i]) end")
    else:
        setup.append("assert(group.IsExist())" if scene == "party" else "assert(not group.IsExist())")
    # Trigger setup in a disposable copy. The shipped scripts stay untouched.
    with (dest / "Scripts/Init.lua").open("a", encoding="utf-8") as f:
        f.write("\nsettings.installCompleted = true\ncommon.DelayedCall(1500, function()\n")
        f.write("\n".join(setup) + '\ncommon.LogInfo("Scene", "MUI scenario ready")\nend)\n')
    return ["--fixture", str(fixture), *scenario]


def run(args, addon, scene_args, output, index):
    count = index == 0
    mode = ["count", "--profile-functions"] if count else ["time"]
    dest = output / ("count.json" if count else f"time{index}.json")
    cmd = [args.editor, "--emulate", addon, "--common", args.common, "--ticks", str(FRAMES),
           *scene_args, "--profile", *mode, "--profile-out", dest]
    proc = subprocess.run(cmd, env={**os.environ, "QT_QPA_PLATFORM": "offscreen"},
                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    if proc.returncode or "MUI scenario ready" not in proc.stdout:
        raise RuntimeError(f"{dest}\n{proc.stdout[:2000]}")
    data = json.loads(dest.read_text(encoding="utf-8"))
    sites = data["sites"]
    if sum(s["calls"] for s in sites if s["kind"] == "frame") != FRAMES:
        raise RuntimeError(f"Incomplete frame sample in {dest}")
    field = "ticks" if count else "nanos"
    return {kind: sum(s[field] for s in sites if s["kind"] == kind)
            for kind in ("frame", "event", "delayed")}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--editor", type=Path, default=ROOT.parent / "AOUIEditor-qt/build/aouieditor")
    parser.add_argument("--common", type=Path, default=ROOT.parent / "allods-samples-2026-07/SampleCommon")
    parser.add_argument("--baseline", type=Path, required=True, help="original ModernUI addon folder")
    parser.add_argument("--out", type=Path, required=True, help="new directory for JSON profiles")
    parser.add_argument("--runs", type=int, default=5)
    parser.add_argument("--scenes", choices=SCENES, nargs="+", default=SCENES)
    args = parser.parse_args()
    if args.runs < 1:
        parser.error("--runs must be positive")
    resources = args.editor.resolve().parents[1] / "resources/emu"
    args.out.mkdir(parents=True)
    sources = {"before": args.baseline, "after": ROOT / "src/ModernUI"}
    summary = {}
    with tempfile.TemporaryDirectory() as work:
        tmp = Path(work)
        fixtures(resources, tmp)
        for scene in args.scenes:
            samples = {key: [] for key in sources}
            for key in sources:
                (args.out / key / scene).mkdir(parents=True)
            # Alternate execution order to distribute host warm-up and load.
            for index in range(args.runs + 1):
                for key in (reversed(sources) if index % 2 else sources):
                    addon = tmp / "ModernUI"
                    options = prepare(sources[key], addon, scene, resources)
                    samples[key].append(run(args, addon, options, args.out / key / scene, index))
                    shutil.rmtree(addon)
            summary[scene] = {}
            for key, (count, *times) in samples.items():
                medians = {k: statistics.median(row[k] for row in times) / 1e6 for k in count}
                summary[scene][key] = {"ticks": count, "median_ms": medians}
                print(f"{scene:8} {key:6}  frame {count['frame']:8}  {medians['frame']:7.2f} ms"
                      f"  events {medians['event']:6.2f} ms  delayed {medians['delayed']:6.2f} ms", flush=True)
    (args.out / "summary.json").write_text(json.dumps(summary, indent=2) + "\n")


if __name__ == "__main__":
    main()
