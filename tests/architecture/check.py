"""Verify the shipped script graph, including case-sensitive XDB paths."""
from collections import Counter
from pathlib import Path
import re

root = Path("src/ModernUI")
manifest = next(root.glob("AddonDesc*.xdb")).read_text()
scripts = re.findall(r'href="(Scripts/.*?\.lua)"', manifest)
assert scripts[-1] == "Scripts/Init.lua"
own = {str(f.relative_to(root)) for f in (root / "Scripts").rglob("*.lua") if "Libs" not in f.parts}
assert Counter(s for s in scripts if "/Libs/" not in s) == Counter(own)
for script in own:
    source = (root / script).read_text()
    assert not re.search(r"^\s*common\.RegisterFrameHandler\(", source, re.M), script
print(f"Verified {len(own)} scripts")

# The module graph includes state reads as well as calls. Services are shared
# dependencies. A controller can publish changes to observers via AceEvent.
from graphlib import TopologicalSorter
modules = {p.name for p in (root / "Scripts/Modules").iterdir() if p.is_dir()}
graph = TopologicalSorter()
allowed = {"E", "Locales", "L"}
declared = set()
for script in sorted(own):
    source = (root / script).read_text()
    code = re.sub(r"--[^\n]*", "", source)
    assert not re.search(r"^\s*function\s+\w+\s*\(", code, re.M), script
    assert not re.search(r"luacheck:.*\b561\b", source), script
    declared.update(re.findall(r'\bGlobal\(\s*"(\w+)"', code))
    if script.startswith("Scripts/Modules/"):
        owner = script.split("/")[2]
        refs = set(re.findall(r"\bE\.(\w+)", code))
        graph.add(owner, *((refs & modules) - {owner}))
assert declared == allowed, declared ^ allowed
print("Module order:", ", ".join(graph.static_order()))

frame_owners = [path for path in own if ":RegisterFrameCallback(" in (root / path).read_text()]
assert frame_owners == ["Scripts/Core/Scheduler.lua"], frame_owners
