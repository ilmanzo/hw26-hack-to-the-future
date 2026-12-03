#!/usr/bin/env python3
"""One-off importer (needs Pillow): builds assets/street.txt, the race background.

    python3 tools/import_street.py longstreet.gif assets/street.txt

Source: "8-bit City Tile Set" by gnudist, CC0, https://opengameart.org/content/8-bit-city-tile-set
(`longstreet.gif`: 302x32 tiles, every 8x8 tile has at most 4 colours and every 16x16 block uses one of
4 palettes). The street is a 64-column loop cut from it (SLICES: start column, width; even numbers, so
the 16x16 attribute blocks stay aligned), the ground is flat road with a dashed lane line.
Rows of the strip used: 12..25 buildings, 26 kerb, 27 road. They land on nametable rows 4..17, 18, 19..29
(rows 0..3 are the HUD and stay blank, see src/screens.c).

assets/street.txt has been edited by hand since the import: do not re-run this script on it, it would
overwrite those edits. The script stays as the record of where the art came from.
"""
import sys

from PIL import Image

# Palettes of the source, [black, dark, mid, light]; the order is the palette order of src/palettes.h.
PALS = [
    [(0, 0, 0), (0x4f, 0x4f, 0x4f), (0xb8, 0xb8, 0xb8), (0xfa, 0xfa, 0xfa)],   # 0 grey (road, HUD text)
    [(0, 0, 0), (0x17, 0x3b, 0x5b), (0x00, 0x7f, 0x87), (0xa7, 0xe3, 0xfa)],   # 1 teal and sky
    [(0, 0, 0), (0x87, 0x6f, 0x00), (0xef, 0xbb, 0x3b), (0xfa, 0xe3, 0x9f)],   # 2 yellow
    [(0, 0, 0), (0x7b, 0x07, 0x00), (0xd7, 0x27, 0x00), (0xfa, 0x73, 0x5f)],   # 3 red
]
SLICES = [(228, 6), (24, 16), (40, 22), (92, 4), (96, 16)]   # sky, red, yellow, sky, grey: 64 columns
BUILDING_ROWS = range(12, 26)
KERB_ROW, ROAD_ROW = 26, 27
LANE_ROW = 24                                                # nametable row of the dashed lane line
ROWS = 26                                                    # nametable rows 4..29


def main():
    src, out = sys.argv[1], sys.argv[2]
    im = Image.open(src).convert("RGB")
    px = im.load()
    cols = [c for start, width in SLICES for c in range(start, start + width)]
    assert len(cols) == 64

    # RGB picture, 64 tile columns by ROWS tile rows (row 0 = nametable row 4)
    strip_rows = list(BUILDING_ROWS) + [KERB_ROW] + [ROAD_ROW] * (ROWS - len(BUILDING_ROWS) - 1)
    rgb = [[px[c * 8 + x, r * 8 + y] for c in cols for x in range(8)] for r in strip_rows for y in range(8)]
    lane = LANE_ROW - 4
    for tx in range(64):
        if tx % 4 < 2:
            for y in (3, 4):
                for x in range(8):
                    rgb[lane * 8 + y][tx * 8 + x] = PALS[0][2]

    attr = []
    pic = [[0] * 512 for _ in range(ROWS * 8)]
    for by in range(ROWS // 2):
        line = ""
        for bx in range(32):
            colours = {rgb[by * 16 + y][bx * 16 + x] for y in range(16) for x in range(16)} - {(0, 0, 0)}
            pal = next((p for p, pal in enumerate(PALS) if colours <= set(pal)), None)
            assert pal is not None, f"block {bx},{by} uses colours of two palettes: {colours}"
            line += str(pal)
            for y in range(16):
                for x in range(16):
                    pic[by * 16 + y][bx * 16 + x] = PALS[pal].index(rgb[by * 16 + y][bx * 16 + x])
        attr.append(line)

    with open(out, "w") as f:
        f.write("# The race background: a 64-column street loop (two nametables), nametable rows 4..29.\n"
                "# Made by tools/import_street.py from \"8-bit City Tile Set\" by gnudist, CC0,\n"
                "# https://opengameart.org/content/8-bit-city-tile-set (see the Credits in README.md). Edit this file by hand.\n"
                "# Picture: 208 lines of 512 pixels, '.' = colour 0 (black), '1' '2' '3' = colours 1-3.\n"
                "# Then 13 lines of 32 digits: the palette (0-3) of each 16x16 block, see race_bg_palette in src/palettes.h\n"
                "# (0 grey: road and HUD text, 1 teal and sky, 2 yellow, 3 red). Blocks must keep their tiles to 4 colours.\n")
        for row in pic:
            f.write("".join(".123"[v] for v in row) + "\n")
        for line in attr:
            f.write(line + "\n")
    print(f"[OK] wrote {out}")


if __name__ == "__main__":
    main()
