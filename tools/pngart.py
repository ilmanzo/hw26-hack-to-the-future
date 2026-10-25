#!/usr/bin/env python3
"""
pngart.py
Reads a sprite sheet image (PNG, with Pillow) into the ASCII art that build_chr.py slices into tiles.

Colours (the RGB values are how the game shows them; the NES colours are in palettes.h):
  '.' transparent   alpha under 128, or palette index 0
  '1' light green   (136, 216, 0),   or palette index 1
  '2' dark green    (56, 135, 0),    or palette index 2
  '3' white         (255, 254, 255), or palette index 3
A sheet is 16 px wide and a multiple of 16 tall: one 16x16 pose under the other. An RGB(A) pixel that is
not close to a slot colour (anti-aliasing, a wrong colour) is an error that names its position.

  python3 tools/pngart.py sheet.png     print the art
  python3 tools/pngart.py --selftest    write sheets, read them back, check the errors
"""

import sys

from PIL import Image

SLOT = {'1': (136, 216, 0), '2': (56, 135, 0), '3': (255, 254, 255)}
TOLERANCE = 40 ** 2          # squared RGB distance

def poses(path):
    """The sheet as a list of poses, each 16 strings of 16 characters ('.', '1', '2', '3')."""
    im = Image.open(path)
    w, h = im.size
    if w != 16 or h % 16:
        raise ValueError("%s: %dx%d, expected 16 wide and a multiple of 16 tall (1 pixel = 1 NES pixel)" % (path, w, h))
    indexed = im.mode == 'P'
    px = (im if indexed else im.convert('RGBA')).load()
    art = []
    for y in range(h):
        row = ''
        for x in range(w):
            p = px[x, y]
            if indexed:
                if p > 3:
                    raise ValueError("%s: pixel (%d,%d) has palette index %d, expected 0-3" % (path, x, y, p))
                row += '.123'[p]
            elif p[3] < 128:
                row += '.'
            else:
                d, ch = min((sum((u - v) ** 2 for u, v in zip(p[:3], c)), k) for k, c in SLOT.items())
                if d > TOLERANCE:
                    raise ValueError("%s: pixel (%d,%d) is %s, not one of the 3 slot colours" % (path, x, y, p[:3]))
                row += ch
        art.append(row)
    return [art[i:i + 16] for i in range(0, h, 16)]

def selftest():
    import os
    import random
    import tempfile

    def expect_error(path, text):
        try:
            poses(path)
        except ValueError as e:
            assert text in str(e), e
        else:
            raise AssertionError(text)

    random.seed(3)
    art = [''.join(random.choice('..123') for _ in range(16)) for _ in range(32)]
    with tempfile.TemporaryDirectory() as d:
        p = os.path.join(d, 't.png')
        rgba = Image.new('RGBA', (16, 32))
        idx = Image.new('P', (16, 32))
        idx.putpalette([0, 0, 0] + [c for k in '123' for c in SLOT[k]])
        for y, row in enumerate(art):
            for x, ch in enumerate(row):
                rgba.putpixel((x, y), SLOT[ch] + (255,) if ch != '.' else (0, 0, 0, 0))
                idx.putpixel((x, y), '.123'.index(ch))
        rgba.save(p)
        assert poses(p) == [art[:16], art[16:]], "RGBA sheet"
        idx.save(p, bits=2)
        assert poses(p) == [art[:16], art[16:]], "2-bit indexed sheet"
        rgba.putpixel((0, 5), (255, 0, 255, 255))
        rgba.save(p)
        expect_error(p, "pixel (0,5)")
        idx.putpalette([0, 0, 0] + [c for k in '123' for c in SLOT[k]] + [9, 9, 9])    # a 5th entry, so index 4 exists
        idx.putpixel((3, 7), 4)
        idx.save(p, bits=4)
        expect_error(p, "palette index 4")
        rgba.crop((0, 0, 16, 8)).save(p)
        expect_error(p, "16x8")
    print("pngart selftest ok")

if __name__ == "__main__":
    if sys.argv[1:] == ['--selftest']:
        selftest()
    else:
        for pose in poses(sys.argv[1]):
            print('\n'.join(pose) + '\n')
