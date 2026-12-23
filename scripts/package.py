"""Build and verify both ModernUI archives without modifying the checkout."""
import re
import subprocess
import sys
import zipfile
from pathlib import Path


def build(root, out, tag, sha):
    if not re.fullmatch(r'v[0-9]+\.[0-9]+\.[0-9]+', tag) or not re.fullmatch('[a-f0-9]{40}', sha):
        raise ValueError('Invalid release ref')
    out.mkdir(exist_ok=True)
    label = f'{tag} ({sha[:8]})'.encode()
    src = root / 'src'
    data = {p.relative_to(src).as_posix(): p.read_bytes()
            for p in (src / 'ModernUI').rglob('*') if p.is_file()}
    globals_lua = data['ModernUI/Scripts/Globals.lua']
    legacy = b'Global( "ADDON_VERSION", "dev" )'
    current = b'local VERSION = "dev"'
    if globals_lua.count(legacy) + globals_lua.count(current) != 1:
        raise ValueError('Missing or ambiguous Lua version marker')
    lua_marker = legacy if legacy in globals_lua else current
    if lua_marker == current and globals_lua.count(b'Global( "ADDON_VERSION", VERSION )') != 1:
        raise ValueError('Missing or ambiguous version export')
    for path, marker in [('Scripts/Globals.lua', lua_marker),
                         ('AddonDesc.(UIAddon).xdb', b'<version>dev</version>')]:
        name = 'ModernUI/' + path
        if data[name].count(marker) != 1:
            raise ValueError('Missing or ambiguous version marker')
        data[name] = data[name].replace(marker, marker.replace(b'dev', label))
    if b'<author>Hersir</author>' not in data['ModernUI/AddonDesc.(UIAddon).xdb']:
        raise ValueError('Unexpected author')
    for suffix in ('', '-cp1251'):
        if suffix:
            rus = 'ModernUI/Scripts/Locales/rus.lua'
            data[rus] = subprocess.check_output(
                ['iconv', '-f', 'UTF-8', '-t', 'WINDOWS-1251//TRANSLIT'], input=data[rus])
        archive = out / f'ModernUI-{tag[1:]}{suffix}.zip'
        with zipfile.ZipFile(archive, 'w', compression=zipfile.ZIP_DEFLATED) as z:
            for name in sorted(data):
                z.writestr(name, data[name])
        with zipfile.ZipFile(archive) as z:
            if z.namelist() != sorted(data) or any(z.read(n) != d for n, d in data.items()):
                raise ValueError('Release archive mismatch')
    log = (root / 'CHANGELOG.md').read_text()
    notes = re.search(r'^## ' + re.escape(tag) + r'[ \t]*\n(.*?)(?=^## |\Z)', log, re.M | re.S)
    if not notes or not notes[1].strip():
        raise ValueError('Missing release notes')
    (out / 'notes.md').write_text(notes[1].strip() + '\n')


if __name__ == '__main__':
    build(Path.cwd(), Path('dist'), *sys.argv[1:])
