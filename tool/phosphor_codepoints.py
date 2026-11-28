"""Converts `PhosphorIconsRegular.name` / Fill / Bold references in lib/core/icons.dart
into plain IconData codepoints (Flutter 3.47 made IconData final, so the
phosphor_flutter classes can't be imported; only its font files are used).

Usage: add a line like
    static const IconData music = PhosphorIconsRegular.musicNotes;
to lib/core/icons.dart, then run:  python tool/phosphor_codepoints.py
"""
import glob, os, re

pub = os.path.join(os.environ.get('LOCALAPPDATA', os.path.expanduser('~/.pub-cache')), 'Pub', 'Cache', 'hosted', 'pub.dev')
src = sorted(glob.glob(os.path.join(pub, 'phosphor_flutter-*', 'lib', 'src')))[-1]
cp = {}
for style in ['regular', 'fill', 'bold']:
    t = open(os.path.join(src, f'phosphor_icons_{style}.dart'), encoding='utf-8').read()
    for m in re.finditer(r"static const (\w+) = PhosphorFlatIconData\((0x[0-9a-f]+), '(\w+)'\)", t):
        cp[(style, m.group(1))] = (m.group(2), m.group(3))

path = os.path.join(os.path.dirname(__file__), '..', 'lib', 'core', 'icons.dart')
s = open(path, encoding='utf-8').read()

def rep(m):
    code, fam = cp[(m.group(1).lower(), m.group(2))]
    return f"IconData({code}, fontFamily: 'Phosphor{fam}', fontPackage: 'phosphor_flutter')"

s, n = re.subn(r"PhosphorIcons(Regular|Fill|Bold)\.(\w+)", rep, s)
open(path, 'w', encoding='utf-8').write(s)
print(f'converted {n} icons')
