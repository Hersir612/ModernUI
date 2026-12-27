"""Build and verify both ModernUI archives without modifying the checkout."""
import posixpath
import re
import subprocess
import sys
import xml.etree.ElementTree as ET
import zipfile
from pathlib import Path


VERSION = r'(?:0|[1-9][0-9]*)(?:\.(?:0|[1-9][0-9]*)){2}'
MANIFEST = 'ModernUI/AddonDesc.(UIAddon).xdb'
LOCALE = 'ModernUI/Scripts/Locales/rus.lua'


def _modern(version):
    return tuple(map(int, version.split('.'))) >= (3, 23, 0)


def archive_encoding(name):
    """Return the Russian locale encoding only for a valid release filename."""
    match = re.fullmatch(rf'ModernUI-({VERSION})(-utf8|-cp1251)?\.zip', name)
    if not match:
        raise ValueError('Invalid release filename')
    modern = _modern(match[1])
    if match[2] and match[2] != ('-utf8' if modern else '-cp1251'):
        raise ValueError('Invalid archive suffix for this version')
    if modern:
        return 'utf-8' if match[2] else 'cp1251'
    return 'cp1251' if match[2] else 'utf-8'


def _filter_resources(data):
    """Follow local XDB references, retaining the texture families shipped by AAS."""
    textures = {path.rsplit('.(', 1)[0] for path in data if path.endswith('.(UITexture).bin')}
    resources = {path for path in data if path.endswith('.xdb')}
    pending = [MANIFEST] + [path for path in resources if path.rsplit('.(', 1)[0] in textures]
    seen = set()
    while pending:
        path = pending.pop()
        if path in seen:
            continue
        if path not in resources:
            raise ValueError('Missing referenced XDB')
        seen.add(path)
        for node in ET.fromstring(data[path]).iter():
            ref = node.get('href', '').partition('#')[0].replace('\\', '/')
            if not ref.endswith('.xdb') or ref.startswith('/'):
                continue
            pending.append(posixpath.normpath(posixpath.join(posixpath.dirname(path), ref)))
    for path in resources - seen:
        del data[path]


def _stamp(data, version, sha):
    def replace(name, marker, value):
        if data[name].count(marker) != 1:
            raise ValueError('Missing or ambiguous version marker')
        data[name] = data[name].replace(marker, value)

    if data[MANIFEST].count(b'<author>Hersir</author>') != 1:
        raise ValueError('Unexpected author')
    if _modern(version):
        label = version.encode()
        state = 'ModernUI/Scripts/Core/State.lua'
        replace(state, b'E.VERSION = "dev"', b'E.VERSION = "' + label + b'"')
        replace(state, b'E.revision = ""', b'E.revision = "' + sha[:8].encode() + b'"')
    else:
        label = f'v{version} ({sha[:8]})'.encode()
        path = 'ModernUI/Scripts/Globals.lua'
        direct = b'Global( "ADDON_VERSION", "dev" )'
        local = b'local VERSION = "dev"'
        if data[path].count(direct) + data[path].count(local) != 1:
            raise ValueError('Missing or ambiguous Lua version marker')
        marker = direct if direct in data[path] else local
        if marker == local and data[path].count(b'Global( "ADDON_VERSION", VERSION )') != 1:
            raise ValueError('Missing or ambiguous version export')
        replace(path, marker, marker.replace(b'dev', label))
    replace(MANIFEST, b'<version>dev</version>', b'<version>' + label + b'</version>')


def build(root, out, tag, sha):
    if not re.fullmatch('v' + VERSION, tag) or not re.fullmatch('[a-f0-9]{40}', sha):
        raise ValueError('Invalid release ref')
    version = tag[1:]
    log = (root / 'CHANGELOG.md').read_text(encoding='utf-8')
    notes = re.search(r'^## ' + re.escape(tag) + r'[ \t]*\n(.*?)(?=^## |\Z)', log, re.M | re.S)
    if not notes or not notes[1].strip():
        raise ValueError('Missing release notes')
    src = root / 'src'
    data = {p.relative_to(src).as_posix(): p.read_bytes()
            for p in (src / 'ModernUI').rglob('*') if p.is_file()}
    _stamp(data, version, sha)
    utf8 = data[LOCALE]
    if _modern(version):
        _filter_resources(data)
        cp1251 = utf8.decode('utf-8').encode('cp1251')
        alternate = '-utf8'
    else:
        # Preserve the punctuation substitutions used in the original releases.
        cp1251 = subprocess.check_output(
            ['iconv', '-f', 'UTF-8', '-t', 'WINDOWS-1251//TRANSLIT'], input=utf8)
        alternate = '-cp1251'
    out.mkdir(exist_ok=True)
    for suffix in ('', alternate):
        archive = out / f'ModernUI-{version}{suffix}.zip'
        data[LOCALE] = utf8 if archive_encoding(archive.name) == 'utf-8' else cp1251
        with zipfile.ZipFile(archive, 'w', compression=zipfile.ZIP_DEFLATED) as z:
            for name in sorted(data):
                z.writestr(name, data[name])
        with zipfile.ZipFile(archive) as z:
            if z.namelist() != sorted(data) or any(z.read(n) != d for n, d in data.items()):
                raise ValueError('Release archive mismatch')
    (out / 'notes.md').write_text(notes[1].strip() + '\n', encoding='utf-8')


if __name__ == '__main__':
    build(Path.cwd(), Path('dist'), *sys.argv[1:])
