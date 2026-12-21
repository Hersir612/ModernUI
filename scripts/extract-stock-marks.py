#!/usr/bin/env python3
"""Copy the stock quest and service marks out of the game client into the addon.

The client will not hand its own texture lists to an addon — measured in game
2026-08-23: of "QuestIcons", "OvertipMarks", "DetectorIcons" and the size-
suffixed spellings, none resolve through common.Get{State,Addon}RelatedTexture-
Group, the per-texture getters do not exist in an addon state at all, and
avatar.GetInteractorQuestIconLayers is absent too. So the art comes across as
files, and this script is how it gets here: reproducible, re-runnable, and
explicit about which names it takes.

What it does NOT do is re-encode. A client texture .bin is
zlib( <u32 0><u32 payloadSize> + DXT payload ), which is byte-for-byte the
container the addon's own icons already use, so the payload is copied verbatim
and only the descriptors are written. That also makes the geometry check exact:
DXT5 is one byte per pixel, so payloadSize must equal width * height, and a
mismatch means the guessed size is wrong and the script stops.

Quest scrolls come from the Medium (64x64) set because those are self-contained
— the Large "QuestDone" is a bare tick meant to be stacked on top of a scroll,
while the Medium one is the scroll WITH the tick, and the plate draws one layer.
Service marks only exist at 128x128 in OvertipMarks; DetectorIcons has 32x32 but
in the flatter radar style.

Run from the repo root:
    python3 scripts/extract-stock-marks.py --client <client-directory>
"""

import argparse
import struct
import sys
import zipfile
import zlib
from pathlib import Path

PAK = "data/Packs/Interface.Mini.pak"
QUEST_DIR = "Interface/Ingame/ContextRelatedTextures/QuestIcons/Medium/"
SERVICE_DIR = "Interface/Ingame/ContextRelatedTextures/OvertipMarks/"
OUT = Path("src/ModernUI/Widgets/Nameplates/Texture/Stock")
GROUP_XDB = Path("src/ModernUI/Widgets/Nameplates/Texture/"
                 "StockMarks.(UIRelatedTextures).xdb")

# Every name Nameplates.lua can compute for a quest giver. The matrix is the
# client's own (priority x participants x flavour), minus the combinations it
# never forms: Repeatable forces Low, Secret forces High, and the Progress
# state is unreachable for us because the stock Progress texture is fully
# transparent, so the mark simply stays hidden.
QUEST = [
    "QuestHighSoloCommon", "QuestHighPartyCommon", "QuestHighRaidCommon",
    "QuestHighSoloSecret", "QuestHighPartySecret", "QuestHighRaidSecret",
    "QuestLowSoloCommon", "QuestLowPartyCommon", "QuestLowRaidCommon",
    "QuestLowSoloRepeatable", "QuestLowPartyRepeatable", "QuestLowRaidRepeatable",
    "QuestHighCurrent", "QuestLowCurrent",
    "QuestHighUnavailable", "QuestLowUnavailable",
    "QuestDone", "QuestDoneCurrent",
]

# One per service flag Nameplates.lua reads off object.GetInteractorInfo.
SERVICE = [
    "MarkTeleporter", "MarkMail", "MarkAuction", "MarkSafe", "MarkTrainer",
    "MarkRemort", "MarkCurrencyExchanger", "MarkChangeRoom",
    "MarkRewardsExchange", "MarkMug", "MarkTrader",
]

QUEST_SIZE, SERVICE_SIZE = 64, 128


def payload_size(blob, name):
    """Inflate the container and return its DXT payload length."""
    data = zlib.decompress(blob)
    if len(data) < 8:
        sys.exit(f"{name}: container shorter than its header")
    head, size = struct.unpack("<II", data[:8])
    if head != 0:
        sys.exit(f"{name}: unexpected container word {head}, expected 0")
    if size != len(data) - 8:
        sys.exit(f"{name}: header says {size} bytes, payload is {len(data) - 8}")
    return size


def write_icon(name, blob, size):
    """Copy one texture across and write the two descriptors beside it."""
    got = payload_size(blob, name)
    want = size * size          # DXT5: one byte per pixel, single mip
    if got != want:
        sys.exit(f"{name}: payload {got} B is not {size}x{size} DXT5 ({want} B)")
    (OUT / f"{name}.(UITexture).bin").write_bytes(blob)
    (OUT / f"{name}.(UITexture).xdb").write_text(
        '<?xml version="1.0" encoding="UTF-8" ?>\n'
        "<UITexture>\n"
        "\t<mipSW>-1</mipSW>\n\t<mipsNumber>1</mipsNumber>\n"
        "\t<generateMipChain>false</generateMipChain>\n"
        "\t<type>DXT5</type>\n"
        f"\t<width>{size}</width>\n\t<height>{size}</height>\n"
        f"\t<realWidth>{size}</realWidth>\n\t<realHeight>{size}</realHeight>\n"
        "\t<disableLODControl>false</disableLODControl>\n"
        "\t<alphaTex>true</alphaTex>\n"
        f"\t<binaryFileSize>{len(blob)}</binaryFileSize>\n"
        f'\t<binaryFile href="{name}.(UITexture).bin" />\n'
        "\t<wrap>false</wrap>\n"
        "</UITexture>\n", encoding="utf-8")
    (OUT / f"{name}.(UISingleTexture).xdb").write_text(
        '<?xml version="1.0" encoding="UTF-8" ?>\n'
        "<UISingleTexture>\n"
        f'\t<singleTexture href="{name}.(UITexture).xdb" />\n'
        "</UISingleTexture>\n", encoding="utf-8")
    return got


def write_group(names):
    """The texture list the addon publishes; Nameplates.lua asks it by name."""
    items = "".join(
        "\t\t<Item>\n"
        f"\t\t\t<name>{n}</name>\n"
        f'\t\t\t<textureItem href="Stock/{n}.(UISingleTexture).xdb" />\n'
        "\t\t</Item>\n" for n in names)
    GROUP_XDB.write_text(
        '<?xml version="1.0" encoding="UTF-8" ?>\n'
        "<!-- Stock quest and service marks, copied out of the client by\n"
        "     scripts/extract-stock-marks.py. AddonDesc publishes this list as\n"
        '     the texture group "marks"; Nameplates.lua resolves an icon name\n'
        "     through it after the client's own lists decline. -->\n"
        "<UIRelatedTextures>\n"
        "\t<Items>\n" + items + "\t</Items>\n"
        "</UIRelatedTextures>\n", encoding="utf-8")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--client", required=True,
                    help="game client root (holds data/Packs)")
    args = ap.parse_args()
    pak = Path(args.client) / PAK
    if not pak.is_file():
        sys.exit(f"no interface pack at {pak}")
    OUT.mkdir(parents=True, exist_ok=True)
    total = 0
    with zipfile.ZipFile(pak) as z:
        have = set(z.namelist())
        for folder, names, size in ((QUEST_DIR, QUEST, QUEST_SIZE),
                                    (SERVICE_DIR, SERVICE, SERVICE_SIZE)):
            for name in names:
                entry = f"{folder}{name}.(UITexture).bin"
                if entry not in have:
                    sys.exit(f"{name}: {entry} is not in the pack")
                blob = z.read(entry)
                total += write_icon(name, blob, size)
                print(f"  {name}: {size}x{size} DXT5, {len(blob)} B packed")
    write_group(QUEST + SERVICE)
    print(f"{len(QUEST) + len(SERVICE)} marks -> {OUT} "
          f"({total // 1024} KiB of texels)")


if __name__ == "__main__":
    main()
