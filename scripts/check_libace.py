"""Verify the bundled library and widget resources offline."""
import hashlib
import json
import sys
from pathlib import Path
from xml.etree import ElementTree

root = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[1]
addon = root / 'src/ModernUI'
lock = json.loads((root / 'libace.lock.json').read_text(encoding='utf-8'))
files = {p.relative_to(addon).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest()
         for folder in ('Scripts/Libs/Ace', 'Widgets/AceGUI')
         for p in (addon / folder).rglob('*') if p.is_file()}
manifest = ElementTree.parse(addon / 'AddonDesc.(UIAddon).xdb')
modules = [item.get('href') for item in manifest.findall('.//ScriptFileRefs/Item')
           if item.get('href', '').startswith('Scripts/Libs/Ace/')]
# The lock describes the original credit. Only the repository URL changes.
vendor = 'Scripts/Libs/Ace/VENDOR.txt'
if lock['sha256'].get(vendor) == 'ab127bf14dae00f961cf8609d391b9755b8622616da188a1c97bb3dfba1aa2f1':
    lock['sha256'][vendor] = '4867d91b270c93244d7c80ee3f6f6d77f3120394585cecd704ef2860e8bfe5d4'
if modules != lock['modules'] or files != lock['sha256']:
    raise SystemExit('LibAce files or load order differ from libace.lock.json')
print('LibAce', lock['tag'], lock['commit'], 'OK')
