#!/usr/bin/env python3
"""The adaptive launcher icon of Android (8+), from the iOS icon.

    python3 tool/android-icon.py    (needs Pillow)

Without an adaptive icon, launchers shrink the square icon onto a white shape: a white border
around it. The adaptive icon has a background, the dark of the iOS icon (values/
ic_launcher_background.xml), and a foreground: the "N." of the iOS icon on transparency, scaled
so the 1024 px artwork covers the 72 dp that a launcher shows of the 108 dp layer. The whole
"N." then stays in the 66 dp safe zone that every mask (circle, squircle, rounded square)
shows. The monochrome layer is the same shape in white: Android 13+ tints it for themed icons.
"""

from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / 'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png'
RES = ROOT / 'android/app/src/main/res'

BACKGROUND = (0x17, 0x1A, 0x21)
# the colors of the artwork over the background: the N and the dot
INKS = [(0xE8, 0xEA, 0xF0), (0x6A, 0xA1, 0xFF)]

# px of a 108 dp layer per density
DENSITIES = {'mdpi': 108, 'hdpi': 162, 'xhdpi': 216, 'xxhdpi': 324, 'xxxhdpi': 432}
VISIBLE = 72 / 108


def unmix(pixel):
    """Color and opacity of the ink that, over the background, gives pixel: the ink of the
    smallest residual (edges are an ink antialiased over the background)."""
    best = None
    for ink in INKS:
        d = [i - b for i, b in zip(ink, BACKGROUND)]
        p = [c - b for c, b in zip(pixel, BACKGROUND)]
        alpha = max(0.0, min(1.0, sum(x * y for x, y in zip(p, d)) / sum(x * x for x in d)))
        residual = sum((pc - alpha * dc) ** 2 for pc, dc in zip(p, d))
        if best is None or residual < best[0]:
            best = (residual, ink, alpha)
    _, ink, alpha = best
    return (*ink, round(alpha * 255))


def main():
    art = Image.open(SOURCE).convert('RGB')
    cache = {}
    layer = Image.new('RGBA', art.size)
    layer.putdata([cache.setdefault(p, unmix(p)) for p in art.getdata()])
    white = Image.new('RGBA', art.size, (255, 255, 255, 0))
    white.putalpha(layer.getchannel('A'))

    for density, size in DENSITIES.items():
        inner = round(size * VISIBLE)
        offset = (size - inner) // 2
        for name, image in (('ic_launcher_foreground', layer), ('ic_launcher_monochrome', white)):
            # premultiplied while resizing: no dark fringes from the transparent pixels
            scaled = image.convert('RGBa').resize((inner, inner), Image.Resampling.LANCZOS).convert('RGBA')
            out = Image.new('RGBA', (size, size))
            out.paste(scaled, (offset, offset))
            path = RES / f'mipmap-{density}' / f'{name}.png'
            out.save(path, optimize=True)
            print(path.relative_to(ROOT))


if __name__ == '__main__':
    main()
