"""Static TTF fonts for the Flutter app, made from the variable Geist fonts the web app ships.

Reads the latin woff2 files of @fontsource-variable/geist and geist-mono (node_modules) and writes
one TTF per weight to mobile/assets/fonts/, with the OFL licence. Needs fontTools and brotli.
Run from the repository root: python scripts/flutter-fonts.py
"""
import shutil
from pathlib import Path

from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / 'mobile' / 'assets' / 'fonts'
FONTS = {
    'Geist': ('geist', 'geist-latin-wght-normal.woff2', [400, 500, 600, 700]),
    'GeistMono': ('geist-mono', 'geist-mono-latin-wght-normal.woff2', [400, 500]),
}

OUT.mkdir(parents=True, exist_ok=True)
for family, (pkg, file, weights) in FONTS.items():
    src = ROOT / 'node_modules' / '@fontsource-variable' / pkg / 'files' / file
    for w in weights:
        font = TTFont(src)
        static = instantiateVariableFont(font, {'wght': w})
        static.flavor = None  # plain TTF, not woff2
        static.save(OUT / f'{family}-{w}.ttf')
        print(f'{family}-{w}.ttf')
shutil.copy(ROOT / 'node_modules' / '@fontsource-variable' / 'geist' / 'LICENSE', OUT / 'OFL.txt')
