#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Compare two ModernUI folders with the same installed AAS build. No client required."""

import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
import os
from pathlib import Path
import shutil
import statistics
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]
SCENES = ("solo", "party", "raid", "details", "preview", "all")
FRAMES = 2000


def snapshot_inputs(resources, dest):
    """Freeze the same inputs for every scene, revision and repetition."""
    dest.mkdir()
    for name in ("world_default.json", "world_raid.json", "scenario_raidboss.json"):
        shutil.copyfile(resources / name, dest / name)

    def load(name):
        return json.loads((dest / name).read_text(encoding="utf-8"))

    solo = load("world_default.json")
    for key in ("group", "pet", "target"):
        solo.pop(key, None)
    (dest / "solo.json").write_text(json.dumps(solo), encoding="utf-8")
    raid = load("world_raid.json")
    # AOUIEditor ships 25 players. The avatar is implicit in subgroup 1.
    members = [member for group in raid["raid"] for member in group][:23]
    raid["raid"] = [members[:5], members[5:11], members[11:17], members[17:]]
    (dest / "raid.json").write_text(json.dumps(raid), encoding="utf-8")
    return {f.name: hashlib.sha256(f.read_bytes()).hexdigest() for f in sorted(dest.glob("*.json"))}


def prepare(source, dest, scene, resources):
    shutil.copytree(source, dest)
    fixture = resources / "solo.json"
    scenario = []
    setup = []
    if scene == "party":
        fixture = resources / "world_default.json"
    if scene in ("raid", "details"):
        fixture = resources / "raid.json"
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
    script = ("\nsettings.installCompleted = true\ncommon.DelayedCall(1500, function()\n"
              + "\n".join(setup) + '\ncommon.LogInfo("Scene", "MUI scenario ready")\nend)\n')
    if (dest / "Scripts/Core/Engine.lua").exists():
        bindings = {"settings": "E.Config.profile", "applyAllRefresh": "E.Config.ApplyAllRefresh",
                    "muiTestCommand": "E.TestMode.MuiTestCommand", "muiTest": "E.TestMode.active",
                    "wtRaidGroup": "E.Group.wtRaidGroup", "raidMembers": "E.Roster.raidMembers"}
        script = re.sub(r"\b(" + "|".join(bindings) + r")\b", lambda m: bindings[m[0]], script)
    with (dest / "Scripts/Init.lua").open("a", encoding="utf-8") as f:
        f.write(script)
    return ["--fixture", str(fixture), *scenario]


def run(args, addon, scene_args, output, index):
    count = index == 0
    mode = ["count", "--profile-functions"] if count else ["time"]
    dest = output / ("count.json" if count else f"time{index}.json")
    common = ["--common", args.common] if args.common else []
    cmd = [args.editor, "--emulate", addon, *common, "--ticks", str(FRAMES),
           *scene_args, "--profile", *mode, "--profile-out", dest]
    proc = subprocess.run(cmd, env={**os.environ, "QT_QPA_PLATFORM": "offscreen"},
                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    if proc.returncode or "MUI scenario ready" not in proc.stdout:
        raise RuntimeError(f"{dest}\n{proc.stdout[:2000]}")
    data = json.loads(dest.read_text(encoding="utf-8"))
    data["aas"] = args.aas
    data["input_sha256"] = args.input_sha256
    dest.write_text(json.dumps(data, indent=2) + "\n")
    sites = data["sites"]
    if sum(s["calls"] for s in sites if s["kind"] == "frame") != FRAMES:
        raise RuntimeError(f"Incomplete frame sample in {dest}")
    field = "ticks" if count else "nanos"
    return {kind: sum(s[field] for s in sites if s["kind"] == kind)
            for kind in ("frame", "event", "delayed")}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--editor", type=Path, help="path to AAS (default: AOUIEDITOR or aas on PATH)")
    parser.add_argument("--common", type=Path, help="optional SampleCommon directory (overrides SAMPLE_COMMON)")
    parser.add_argument("--resources", type=Path, default=Path(__file__).with_name("fixtures"),
                        help="directory with AAS worlds and raid scenario (default: pinned fixtures)")
    parser.add_argument("--baseline", type=Path, required=True, help="original ModernUI addon folder")
    parser.add_argument("--out", type=Path, required=True, help="new directory for JSON profiles")
    parser.add_argument("--runs", type=int, default=5)
    parser.add_argument("--scenes", choices=SCENES, nargs="+", default=SCENES)
    parser.add_argument("--jobs", type=int, default=1, help="parallel scenes")
    args = parser.parse_args()
    if args.runs < 1 or args.jobs < 1:
        parser.error("--runs and --jobs must be positive")
    editor = str(args.editor.resolve()) if args.editor else os.environ.get("AOUIEDITOR") or "aas"
    args.editor = shutil.which(editor)
    if not args.editor:
        parser.error(f"AAS executable not found: {editor}")
    version = subprocess.check_output([args.editor, "--version"], text=True,
                                      env={**os.environ, "QT_QPA_PLATFORM": "offscreen"}).strip()
    if not re.fullmatch(r"\d+\.\d+\.\d+", version):
        parser.error(f"Unexpected AAS version: {version}")
    common = args.common or os.environ.get("SAMPLE_COMMON")
    if common:
        args.common = Path(common).resolve()
        if not args.common.is_dir():
            parser.error(f"Invalid SampleCommon directory: {args.common}")
    args.out.mkdir(parents=True)
    resources = args.out.resolve() / "inputs"
    args.input_sha256 = snapshot_inputs(args.resources, resources)
    sources = {"before": args.baseline, "after": ROOT / "src/ModernUI"}
    args.aas = {"version": version}
    summary = {"aas": args.aas, "frames": FRAMES, "runs": args.runs, "jobs": args.jobs,
               "input_sha256": args.input_sha256}

    def compare(scene):
        with tempfile.TemporaryDirectory() as work:
            tmp = Path(work)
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
    with ThreadPoolExecutor(max_workers=args.jobs) as pool:
        list(pool.map(compare, args.scenes))
    (args.out / "summary.json").write_text(json.dumps(summary, indent=2) + "\n")


if __name__ == "__main__":
    main()
