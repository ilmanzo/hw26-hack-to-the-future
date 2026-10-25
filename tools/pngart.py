#!/usr/bin/env python3
"""
pngart.py
Reads a sprite sheet PNG into the ASCII art that build_chr.py slices into tiles. Standard library only,
so the build needs no extra package.

Colours (the RGB values are how the game shows them; the NES colours are in palettes.h):
  '.' transparent   alpha under 128, or palette index 0
  '1' light green   (136, 216, 0),   or palette index 1
  '2' dark green    (56, 135, 0),    or palette index 2
  '3' white         (255, 254, 255), or palette index 3
A sheet is 16 px wide and a multiple of 16 tall: one 16x16 pose under the other. An RGB(A) pixel that is
not close to a slot colour (anti-aliasing, a wrong colour) is an error that names its position.
Reads non-interlaced PNGs of 1-8 bits per sample (grey, RGB, indexed, with or without alpha).

  python3 tools/pngart.py sheet.png     print the art
  python3 tools/pngart.py --selftest    encode PNGs with every filter and read them back
"""

import struct
import sys
import zlib

SLOT = {'1': (136, 216, 0), '2': (56, 135, 0), '3': (255, 254, 255)}
TOLERANCE = 40 ** 2          # squared RGB distance

def _paeth(a, b, c):
    p = a + b - c
    pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
    return a if pa <= pb and pa <= pc else b if pb <= pc else c

def decode(path):
    """-> (width, height, pixels, indexed): pixels[y][x] is a palette index if indexed, else (r, g, b, a)."""
    data = open(path, 'rb').read()
    if data[:8] != b'\x89PNG\r\n\x1a\n':
        raise ValueError(path + ": not a PNG")
    pos, idat = 8, b''
    while pos < len(data):
        n, kind = struct.unpack('>I4s', data[pos:pos + 8])
        body, pos = data[pos + 8:pos + 8 + n], pos + 12 + n
        if kind == b'IHDR':
            w, h, depth, ctype, _, _, interlace = struct.unpack('>IIBBBBB', body)
        elif kind == b'IDAT':
            idat += body
    if interlace or depth > 8:
        raise ValueError(path + ": interlaced or 16-bit PNG, export an 8-bit non-interlaced one")
    chans = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}[ctype]
    bpp = max(1, chans * depth // 8)
    stride = (w * chans * depth + 7) // 8
    raw = zlib.decompress(idat)
    prev, pixels = bytearray(stride), []
    for y in range(h):
        f = raw[y * (stride + 1)]
        line = bytearray(raw[y * (stride + 1) + 1:(y + 1) * (stride + 1)])
        for i in range(stride):
            a = line[i - bpp] if i >= bpp else 0
            b = prev[i]
            c = prev[i - bpp] if i >= bpp else 0
            line[i] = (line[i] + (0, a, b, (a + b) // 2, _paeth(a, b, c))[f]) & 255
        prev = line
        mask = (1 << depth) - 1
        samples = ([(line[(i * depth) // 8] >> (8 - depth - (i * depth) % 8)) & mask for i in range(w * chans)]
                   if depth < 8 else list(line))
        row = []
        for x in range(w):
            s = samples[x * chans:(x + 1) * chans]
            if ctype == 3:
                row.append(s[0])
            elif ctype in (0, 4):
                v = s[0] * 255 // mask
                row.append((v, v, v, s[1] if ctype == 4 else 255))
            else:
                row.append((s[0], s[1], s[2], s[3] if ctype == 6 else 255))
        pixels.append(row)
    return w, h, pixels, ctype == 3

def poses(path):
    """The sheet as a list of poses, each 16 strings of 16 characters ('.', '1', '2', '3')."""
    w, h, pixels, indexed = decode(path)
    if w != 16 or h % 16:
        raise ValueError("%s: %dx%d, expected 16 wide and a multiple of 16 tall (1 pixel = 1 NES pixel)" % (path, w, h))
    art = []
    for y in range(h):
        row = ''
        for x in range(w):
            p = pixels[y][x]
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

    def encode(path, w, h, ctype, depth, rows, plte=b''):
        """A PNG whose rows use the five filters in turn (rows: bytes per scanline, already packed)."""
        bpp = max(1, {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}[ctype] * depth // 8)
        raw, prev = b'', bytes(len(rows[0]))
        for y, line in enumerate(rows):
            f, out = y % 5, bytearray()
            for i, v in enumerate(line):
                a, b = (line[i - bpp] if i >= bpp else 0), prev[i]
                c = prev[i - bpp] if i >= bpp else 0
                if f == 4:
                    p = a + b - c
                    pred = a if abs(p - a) <= abs(p - b) and abs(p - a) <= abs(p - c) else b if abs(p - b) <= abs(p - c) else c
                else:
                    pred = (0, a, b, (a + b) // 2)[f]
                out.append((v - pred) & 255)
            raw += bytes([f]) + bytes(out)
            prev = line

        def chunk(kind, body):
            return struct.pack('>I', len(body)) + kind + body + struct.pack('>I', zlib.crc32(kind + body))
        png = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, depth, ctype, 0, 0, 0))
        if plte:
            png += chunk(b'PLTE', plte)
        open(path, 'wb').write(png + chunk(b'IDAT', zlib.compress(raw)) + chunk(b'IEND', b''))

    random.seed(3)
    art = [''.join(random.choice('..123') for _ in range(16)) for _ in range(32)]
    want = [art[:16], art[16:]]
    with tempfile.TemporaryDirectory() as d:
        p = os.path.join(d, 't.png')
        rgba = [b''.join(bytes(SLOT[ch] + (255,)) if ch != '.' else bytes(4) for ch in row) for row in art]
        encode(p, 16, 32, 6, 8, rgba)
        assert poses(p) == want, "RGBA sheet"
        packed = [bytes(sum('.123'.index(row[x + k]) << (6 - 2 * k) for k in range(4)) for x in range(0, 16, 4)) for row in art]
        encode(p, 16, 32, 3, 2, packed, bytes(3 * 4))
        assert poses(p) == want, "2-bit indexed sheet"
        rgba[5] = bytes([255, 0, 255, 255]) + rgba[5][4:]
        encode(p, 16, 32, 6, 8, rgba)
        try:
            poses(p)
            raise AssertionError("a stray colour must be an error")
        except ValueError as e:
            assert "pixel (0,5)" in str(e), e
        encode(p, 16, 8, 6, 8, rgba[:8])
        try:
            poses(p)
            raise AssertionError("a 16x8 sheet must be an error")
        except ValueError:
            pass
    print("pngart selftest ok")

if __name__ == "__main__":
    if sys.argv[1:] == ['--selftest']:
        selftest()
    else:
        for pose in poses(sys.argv[1]):
            print('\n'.join(pose) + '\n')
