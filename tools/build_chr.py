#!/usr/bin/env python3
"""
build_chr.py
Generates an 8KB NES 2bpp CHR-ROM file for "Hack to the Future: Geeko McFly".
Pattern Table 0 ($0000-$0FFF): Background, Font & HUD
Pattern Table 1 ($1000-$1FFF): Sprites (Geeko, Hoverboard, Obstacles, FX)
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pngart
import street

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

CHR_SIZE = 8192
TABLE_SIZE = 4096
TILE_SIZE = 16

def encode_tile(lines):
    """
    Encodes an 8x8 tile from 8 strings of 8 characters each.
    ' ' or '.' = Color 0 (transparent / background)
    '1' or 'x' = Color 1 (e.g. Geeko Green / Road Grey)
    '2' or 'o' = Color 2 (e.g. McFly Orange / Yellow accent)
    '3' or '*' = Color 3 (e.g. White / Highlight)
    """
    plane0 = bytearray(8)
    plane1 = bytearray(8)
    
    for y, line in enumerate(lines[:8]):
        p0 = 0
        p1 = 0
        for x, ch in enumerate(line[:8].ljust(8)):
            c = 0
            if ch in ('1', 'x', 'X', 'g', 'G'):
                c = 1
            elif ch in ('2', 'o', 'O', 'v', 'V'):
                c = 2
            elif ch in ('3', '*', '#', 'w', 'W'):
                c = 3
            bit = 7 - x
            if c & 1:
                p0 |= (1 << bit)
            if c & 2:
                p1 |= (1 << bit)
        plane0[y] = p0
        plane1[y] = p1
        
    return bytes(plane0 + plane1)

def put_sprite(tiles, first, art):
    """Slice an ASCII picture (width/height multiples of 8) into tiles, row-major, from index `first`."""
    cols = len(art[0]) // 8
    for ty in range(len(art) // 8):
        for tx in range(cols):
            tiles[first + ty * cols + tx] = encode_tile([row[tx * 8:tx * 8 + 8] for row in art[ty * 8:ty * 8 + 8]])

def blank_tile():
    return bytes(TILE_SIZE)

def solid_tile(color):
    lines = [str(color) * 8 for _ in range(8)]
    return encode_tile(lines)

# Simple 5x7 / 8x8 font bitmap for ASCII 0x20..0x5F
FONT_RAW = {
    ' ': ["        "] * 8,
    '!': ["   *    ","   *    ","   *    ","   *    ","        ","   *    ","        ","        "],
    '"': ["  * *   ","  * *   ","        ","        ","        ","        ","        ","        "],
    '#': [" * *    ","*****   "," * *    ","*****   "," * *    ","        ","        ","        "],
    "'": ["   *    ","   *    ","  *     ","        ","        ","        ","        ","        "],
    '%': ["**   *  ","**  *   ","   *    ","  *   **"," *    **","        ","        ","        "],
    '(': ["   *    ","  *     ","  *     ","  *     ","   *    ","        ","        ","        "],
    ')': ["  *     ","   *    ","   *    ","   *    ","  *     ","        ","        ","        "],
    '+': ["        ","   *    "," *****  ","   *    ","        ","        ","        ","        "],
    ',': ["        ","        ","        ","        ","        ","   *    ","   *    ","  *     "],
    '-': ["        ","        "," *****  ","        ","        ","        ","        ","        "],
    '.': ["        ","        ","        ","        ","        ","  **    ","  **    ","        "],
    '/': ["     *  ","    *   ","   *    ","  *     "," *      ","        ","        ","        "],
    ':': ["        ","  **    ","  **    ","        ","  **    ","  **    ","        ","        "],
    '0': [" ****   ","*    *  ","*   **  ","* *  *  ","**   *  ","*    *  "," ****   ","        "],
    '1': ["   *    ","  **    ","   *    ","   *    ","   *    ","   *    ","  ***   ","        "],
    '2': [" ****   ","*    *  ","     *  ","   **   "," **     ","*       ","******  ","        "],
    '3': [" ****   ","*    *  ","     *  ","  ***   ","     *  ","*    *  "," ****   ","        "],
    '4': ["*   *   ","*   *   ","*   *   ","******  ","    *   ","    *   ","    *   ","        "],
    '5': ["******  ","*       ","*****   ","     *  ","     *  ","*    *  "," ****   ","        "],
    '6': [" ****   ","*    *  ","*       ","*****   ","*    *  ","*    *  "," ****   ","        "],
    '7': ["******  ","     *  ","    *   ","   *    ","  *     ","  *     ","  *     ","        "],
    '8': [" ****   ","*    *  ","*    *  "," ****   ","*    *  ","*    *  "," ****   ","        "],
    '9': [" ****   ","*    *  ","*    *  "," *****  ","     *  ","*    *  "," ****   ","        "],
    'A': ["  **    "," *  *   ","*    *  ","******  ","*    *  ","*    *  ","*    *  ","        "],
    'B': ["*****   ","*    *  ","*    *  ","*****   ","*    *  ","*    *  ","*****   ","        "],
    'C': [" ****   ","*    *  ","*       ","*       ","*       ","*    *  "," ****   ","        "],
    'D': ["*****   ","*    *  ","*    *  ","*    *  ","*    *  ","*    *  ","*****   ","        "],
    'E': ["******  ","*       ","*       ","*****   ","*       ","*       ","******  ","        "],
    'F': ["******  ","*       ","*       ","*****   ","*       ","*       ","*       ","        "],
    'G': [" ****   ","*    *  ","*       ","*  ***  ","*    *  ","*    *  "," ****   ","        "],
    'H': ["*    *  ","*    *  ","*    *  ","******  ","*    *  ","*    *  ","*    *  ","        "],
    'I': [" ****   ","  **    ","  **    ","  **    ","  **    ","  **    "," ****   ","        "],
    'J': ["    **  ","    **  ","    **  ","    **  ","*   **  ","*   **  "," ****   ","        "],
    'K': ["*    *  ","*   *   ","*  *    ","***     ","*  *    ","*   *   ","*    *  ","        "],
    'L': ["*       ","*       ","*       ","*       ","*       ","*       ","******  ","        "],
    'M': ["*    *  ","**  **  ","* ** *  ","*    *  ","*    *  ","*    *  ","*    *  ","        "],
    'N': ["*    *  ","**   *  ","* *  *  ","*  * *  ","*   **  ","*    *  ","*    *  ","        "],
    'O': [" ****   ","*    *  ","*    *  ","*    *  ","*    *  ","*    *  "," ****   ","        "],
    'P': ["*****   ","*    *  ","*    *  ","*****   ","*       ","*       ","*       ","        "],
    'Q': [" ****   ","*    *  ","*    *  ","*    *  ","*  * *  ","*   **  "," **** * ","        "],
    'R': ["*****   ","*    *  ","*    *  ","*****   ","*  *    ","*   *   ","*    *  ","        "],
    'S': [" ****   ","*    *  ","*       "," ****   ","     *  ","*    *  "," ****   ","        "],
    'T': ["******  ","  **    ","  **    ","  **    ","  **    ","  **    ","  **    ","        "],
    'U': ["*    *  ","*    *  ","*    *  ","*    *  ","*    *  ","*    *  "," ****   ","        "],
    'V': ["*    *  ","*    *  ","*    *  ","*    *  "," *  *   ","  **    ","  **    ","        "],
    'W': ["*    *  ","*    *  ","*    *  ","* ** *  ","**  **  ","*    *  ","*    *  ","        "],
    'X': ["*    *  "," *  *   ","  **    ","  **    "," *  *   ","*    *  ","*    *  ","        "],
    'Y': ["*    *  "," *  *   ","  **    ","  **    ","  **    ","  **    ","  **    ","        "],
    'Z': ["******  ","     *  ","    *   ","   *    ","  *     "," *      ","******  ","        "],
}

def make_bg_table():
    tiles = [blank_tile()] * 256
    
    # 1. Populate ASCII font into tiles 0x20 .. 0x5F
    for char, grid in FONT_RAW.items():
        idx = ord(char)
        if idx < 256:
            tiles[idx] = encode_tile(grid)
            
    # 2. The race background (tools/street.py, assets/street.txt) takes its tiles at the end of this
    #    function, from the ids that are still free.

    # 0x88: Time Warp Speed Dash FX
    tiles[0x88] = encode_tile([
        "  *   * ",
        "   * *  ",
        "********",
        "   * *  ",
        "  *   * ",
        "        ",
        "********",
        "        "
    ])

    # --- Room tiles (plan.md 8a.3): tile classes by index: 0xC0-0xDF solid, others decor ---
    # 0x01-0x09: hack progress bar, 0..8 pixels filled (colour 3) over a track (colour 1)
    for k in range(9):
        band = ''.join('3' if x < k else '1' for x in range(8))
        tiles[0x01 + k] = encode_tile(["        ", "        ", band, band, band, band, "        ", "        "])

    # 0xC0 / 0xC1: solid brick (palette 0 of the room: 1 mortar, 2 brick, 3 highlight); 0xC0 has a lit top edge
    brick = ["22222221", "22222221", "22222221", "11111111", "22122222", "22122222", "22122222", "11111111"]
    tiles[0xC1] = encode_tile(brick)
    tiles[0xC0] = encode_tile(["33333333", "22222221"] + brick[2:])

    # The terminals Geeko hacks, one look per era (2x2 tiles, row-major; src/room.c term_tile[]): waiting (the screen in
    # colour 2) then hacked (colour 3, green), 4 + 4 tiles each. 1990 a CRT at 0x90, 2000 a tower PC at 0xD8, 2010 a
    # laptop at 0xE3, 2020 (and the boss) a glass screen at 0xEB. Room palette 1 (frame, waiting, hacked), set per era.
    def row16(*parts):
        r = ''.join(parts)
        assert len(r) == 16, (len(r), r)
        return r
    blank16 = " " * 16
    def crt(fill):                                  # 1990
        prompt = [(1, 2), (3, 4), (5, 6), (3, 4), (1, 2, 8, 9, 10)]   # a '>' and a '_'
        art = ["                ", "  111111111111  ", " 11" + fill * 10 + "11 "]
        for cols in prompt:
            line = [fill] * 12
            for c in cols:
                line[c] = '1'
            art.append(" 1" + ''.join(line) + "1 ")
        art += [" 11" + fill * 10 + "11 ", "  111111111111  ", "     111111     ", "    11111111    ",
                "   1111111111   ", "   1  1  1  1   ", "                ", "                "]
        return art
    def tower(fill):                                # 2000: a CRT monitor and a tower, whose LED shows the state too
        art = [blank16, row16(" ", "1" * 10, " " * 5)]
        for k in range(6):
            art.append(row16(" 1", fill * 8, "1 1111" if k % 2 == 0 else "1 1  1"))
        art += [row16(" ", "1" * 10, " 1" + fill * 2 + "1"), row16("    1111    1  1"), row16("    1111    1  1"),
                row16("  11111111  1  1"), row16(" 1111111111 1  1"), row16(" 1  1111  1 1111"), blank16, blank16]
        return art
    def laptop(fill):                               # 2010
        art = [blank16, blank16, blank16, blank16, row16(" ", "1" * 14, " ")]
        for k in range(5):
            line = list(" 1" + fill * 12 + "1 ")
            if k in (1, 3):
                for c in range(3, 6 if k == 1 else 5):
                    line[c] = '1'                   # a prompt
            art.append(row16(''.join(line)))
        art += [row16(" ", "1" * 14, " "), row16("1" * 16), row16("1 1 1 1 1 1 1 11"), row16("1" * 16), blank16, blank16]
        return art
    def glass(fill):                                # 2020, and the boss: a slim screen on a thin stand, a ring on it
        art = [blank16, row16(" ", "1" * 14, " ")]
        for y in range(8):
            line = list(" 1" + fill * 12 + "1 ")
            for x in range(12):
                if 1.6 < ((x - 5.5) ** 2 + (y - 3.5) ** 2) ** 0.5 <= 3.2:
                    line[2 + x] = '1'
            art.append(row16(''.join(line)))
        art += [row16(" ", "1" * 14, " "), row16("       11       "), row16("       11       "),
                row16("    11111111    "), blank16, blank16]
        return art
    for first, style in ((0x90, crt), (0xD8, tower), (0xE3, laptop), (0xEB, glass)):
        for k, fill in enumerate("23"):
            art = style(fill)
            assert len(art) == 16, (style.__name__, len(art))
            put_sprite(tiles, first + 4 * k, art)

    # Time map (src/map.c): 0xA4 path, 0xA8-0xAB era waiting (blue), 0xAC-0xAF era done (green),
    # 0xB0-0xB3 the boss (palette 2 of the room palette: 1 red, 2 orange, 3 green)
    tiles[0xA4] = encode_tile(["        ", "        ", "        ", "33  33  ", "33  33  ", "        ", "        ", "        "])
    def node(fill, ink, mark):
        art = []
        for y in range(16):
            row = ''
            for x in range(16):
                r2 = (x - 7.5) ** 2 + (y - 7.5) ** 2
                row += ' ' if r2 > 56 else ('1' if r2 > 36 else fill)
            art.append(list(row))
        for (x, y) in mark:
            art[y][x] = ink
        return [''.join(r) for r in art]
    check = [(5, 8), (6, 9), (7, 10), (8, 9), (9, 8), (10, 7), (11, 6)]          # a tick
    check = [(x, y) for (x, y) in check] + [(x + 1, y) for (x, y) in check]
    eye = [(x, y) for x in range(6, 10) for y in range(6, 10)]                    # a pupil
    put_sprite(tiles, 0xA8, node('2', '2', []))
    put_sprite(tiles, 0xAC, node('3', '1', check))
    put_sprite(tiles, 0xB0, node('1', '3', eye))

    # 0x98-0x9D gate closed (red and orange bars), 0x9E-0xA3 gate open (green arrow); 2 wide, 3 tall
    # (palette 2 of the room: 1 red, 2 orange, 3 green)
    def gate(open_):
        art = []
        for r in range(24):
            if r in (0, 23):
                art.append("1111111111111111")
            elif open_:
                inner = [' '] * 12
                if r in (9, 13): inner[5] = '3'
                if r in (10, 12): inner[5] = inner[6] = '3'
                if r == 11: inner[1:8] = ['3'] * 7
                art.append("11" + ''.join(inner) + "11")
            else:
                art.append("11" + (("22" * 6) if r % 4 in (1, 2) else ' ' * 12) + "11")
        return art
    put_sprite(tiles, 0x98, gate(False))
    put_sprite(tiles, 0x9E, gate(True))

    # Room hazards on the background (src/room.c): laser emitter 0xF8 and beam 0xF9 (room palette 2: 1 red,
    # 2 orange); sparks 0xFA and the sparking machine 0xFB-0xFE, 2x2 (room palette 3: 1 grey, 2 blue, 3 white).
    # High ids: the street takes its tiles from the low end of street.FREE_TILES.
    tiles[0xF8] = encode_tile(["        ", "        ", "  1111  ", " 122221 ", " 122221 ", "  1111  ", "        ", "        "])
    tiles[0xF9] = encode_tile(["        ", "        ", "        ", "11111111", "22222222", "        ", "        ", "        "])
    tiles[0xFA] = encode_tile(["   33   ", "  33    ", "   33   ", "    33  ", "   33   ", "  33    ", "   33   ", "    33  "])
    put_sprite(tiles, 0xFB, [
        "1111111111111111", "1333333333333331", "1311111111111131", "1312222222222131",
        "1312333333332131", "1312222222222131", "1311111111111131", "1333333333333331",
        "1111111111111111", "    11111111    ", "     111111     ", "      1221      ",
        "      1221      ", "      1111      ", "                ", "                "])

    # The boss room's firewall (src/room.c skin[1]; room palette 2: 1 red, 2 orange) in place of the laser and the sparks:
    # a vent at each end of the wall of flames on the floor (0xA5, flames 0xFF), a ceiling burner (2x2 at 0xF3) whose
    # flames fall in a column (0xF7). The ids are the ones still free.
    tiles[0xA5] = encode_tile(["        ", "        ", "  1111  ", " 122221 ", "12122121", "12222221", " 111111 ", "        "])
    tiles[0xFF] = encode_tile(["        ", "   2  2 ", "  22 22 ", " 2122212", " 2112112", "21111111", "11111111", "22222222"])
    tiles[0xF7] = encode_tile(["   22   ", "  2112  ", " 211112 ", " 211112 ", "  2112  ", " 211112 ", "2111112 ", " 21112  "])
    put_sprite(tiles, 0xF3, [
        "1111111111111111", "1222222222222221", "1212121212121221", "1222222222222221",
        "1111111111111111", "    11111111    ", "     111111     ", "      1221      ",
        "      1221      ", "      1221      ", "      2112      ", "     211112     ",
        "    21111112    ", "    21111112    ", "   2211111122   ", "   2111111112   "])

    # THE MAINFRAME (src/boss.c): the eye, 4x4 tiles (room palette 2: 1 red, 2 orange). Round socket; the middle 2x2
    # tiles are the shutter (0xCE) or the open eye (0xD2), the rest is the ring: top row 0xC2-0xC5, bottom row
    # 0xC6-0xC9, left middle 0xCA-0xCB, right middle 0xCC-0xCD. Then the head's metal (room palette 3: 1 dark grey,
    # 2 blue, 3 white): 0xD6 panel, 0xD7 its lit top edge. 0xC2-0xDF are free here: the street stops at 0xE2.
    def mainframe_eye(open_):
        art = []
        for y in range(32):
            row = ''
            for x in range(32):
                dx, dy = x - 15.5, y - 15.5
                r = (dx * dx + dy * dy) ** 0.5
                c = ' '
                if 12.5 < r <= 15.5:
                    c = '1'
                elif 8 <= x < 24 and 8 <= y < 24:
                    if open_:
                        c = '2' if r <= 7.5 and abs(dx) > 1.5 else ('3' if (x, y) == (12, 12) else ' ')
                    else:
                        c = '1' if y % 4 < 2 else ' '
                row += c
            art.append(row)
        return art
    def eye_tile(art, tx, ty):
        return encode_tile([row[tx * 8:tx * 8 + 8] for row in art[ty * 8:ty * 8 + 8]])
    shut, opened = mainframe_eye(False), mainframe_eye(True)
    for i, (tx, ty) in enumerate([(0, 0), (1, 0), (2, 0), (3, 0), (0, 3), (1, 3), (2, 3), (3, 3), (0, 1), (0, 2), (3, 1), (3, 2)]):
        assert eye_tile(shut, tx, ty) == eye_tile(opened, tx, ty)
        tiles[0xC2 + i] = eye_tile(shut, tx, ty)
    for i, (tx, ty) in enumerate([(1, 1), (2, 1), (1, 2), (2, 2)]):
        tiles[0xCE + i] = eye_tile(shut, tx, ty)
        tiles[0xD2 + i] = eye_tile(opened, tx, ty)
    panel = ["11111111", "11111111", "12111111", "11111111", "11111111", "11111121", "11111111", "11111111"]
    tiles[0xD6] = encode_tile(panel)
    tiles[0xD7] = encode_tile(["33333333", "22222222"] + panel[2:])

    # The race street: last, so that a clash with a tile placed above fails the build (street.FREE_TILES)
    for idx, art in street.build()[0].items():
        assert tiles[idx] == blank_tile(), f"street tile 0x{idx:02X} clashes with another background tile"
        tiles[idx] = encode_tile(art)

    return b''.join(tiles)

def make_spr_table():
    tiles = [blank_tile()] * 256
    
    # --- GEEKO (openSUSE chameleon on a hoverboard) ---
    # Drawn as a PNG sheet, assets/geeko.png (see tools/pngart.py: 16 px wide, one 16x16 pose under the
    # other; sprite sub-palette 0 of palettes.h: 1 light green, 2 dark green, 3 white). put_sprite() slices
    # each pose into 8x8 tiles, row-major. Both poses keep the board in rows 10..15, so it stays at the
    # same height. The idle animation (geeko.c) swaps single tiles: poses 3 and 4 are riding / ducking with
    # the eye shut, riding also with the tail flicked; only the tiles that differ are kept.
    GEEKO_RIDE, GEEKO_DUCK, RIDE_ALT, DUCK_ALT = pngart.poses(os.path.join(ROOT, 'assets', 'geeko.png'))
    put_sprite(tiles, 0x00, GEEKO_RIDE)     # riding: 0x00..0x03
    put_sprite(tiles, 0x04, GEEKO_DUCK)     # ducking, the body squashed onto the board: 0x04..0x07
    def cell(pose, tx, ty):
        return [r[tx * 8:tx * 8 + 8] for r in pose[ty * 8:ty * 8 + 8]]
    # Tile 0x00 stays the same in every frame (the tests find Geeko in OAM by it), and so does what the
    # animation does not swap: riding keeps top-left and bottom-right, ducking top-left and bottom-left.
    assert all(cell(RIDE_ALT, x, y) == cell(GEEKO_RIDE, x, y) for x, y in ((0, 0), (1, 1))), \
        "geeko.png pose 3 may differ from pose 1 only in the top-right (eye) and bottom-left (tail) tiles"
    assert all(cell(DUCK_ALT, x, y) == cell(GEEKO_DUCK, x, y) for x, y in ((0, 0), (0, 1))), \
        "geeko.png pose 4 may differ from pose 2 only in the right-hand (eye) tiles"
    put_sprite(tiles, 0x08, cell(RIDE_ALT, 0, 1))    # tail flicked: 0x08
    put_sprite(tiles, 0x09, cell(RIDE_ALT, 1, 0))    # riding, eye shut: 0x09
    put_sprite(tiles, 0x0A, cell(DUCK_ALT, 1, 0))    # ducking, eye shut: 0x0A (top) and 0x0B (bottom)
    put_sprite(tiles, 0x0B, cell(DUCK_ALT, 1, 1))

    # --- OBSTACLE 1: BUG / GLITCH (16x16 = 4 tiles: 0x10..0x13) ---
    # Top Left
    tiles[0x10] = encode_tile([
        " 1      ",
        "  1     ",
        "   1 111",
        "  111331",
        " 1 11331",
        "1  11111",
        "   22222",
        "1 222222"
    ])
    # Top Right
    tiles[0x11] = encode_tile([
        "      1 ",
        "     1  ",
        "111 1   ",
        "133111  ",
        "1331 1  ",
        "1111  1 ",
        "2222    ",
        "22222 1 "
    ])
    # Bottom Left
    tiles[0x12] = encode_tile([
        " 1 22222",
        "  1 2222",
        "   1 111",
        "  1   11",
        " 1    1 ",
        "1    1  ",
        "1    1  ",
        "        "
    ])
    # Bottom Right
    tiles[0x13] = encode_tile([
        "2222 1  ",
        "222 1   ",
        "111 1   ",
        "11   1  ",
        " 1    1 ",
        "  1    1",
        "  1    1",
        "        "
    ])

    # --- OBSTACLE 2: TRAFFIC CONE (16x16 = 4 tiles: 0x14..0x17, sprite palette 1: 1 dark brown, 2 orange, 3 white) ---
    CONE = [
        "................",
        ".......11.......",
        ".......11.......",
        "......1221......",
        "......1331......",
        ".....133331.....",
        ".....122221.....",
        "....12222221....",
        "....13333331....",
        "...1333333331...",
        "...1222222221...",
        "..122222222221..",
        ".11111111111111.",
        ".12222222222221.",
        ".11111111111111.",
        "................"
    ]
    put_sprite(tiles, 0x14, CONE)

    # --- OBSTACLE 3: AIRBORNE FLYING DRONE (16x16 = 4 tiles: 0x18..0x1B) ---
    # Top Left
    tiles[0x18] = encode_tile([
        "        ",
        "   33333",
        "  311111",
        " 3113333",
        "32213333",
        "32222111",
        " 3322222",
        "   33333"
    ])
    # Top Right
    tiles[0x19] = encode_tile([
        "        ",
        "33333   ",
        "111113  ",
        "3333113 ",
        "33331223",
        "11122223",
        "2222233 ",
        "33333   "
    ])
    # Bottom Left
    tiles[0x1A] = encode_tile([
        "  11   3",
        " 11    1",
        "11      ",
        "11      ",
        " 11     ",
        "  11    ",
        "        ",
        "        "
    ])
    # Bottom Right
    tiles[0x1B] = encode_tile([
        "3   11  ",
        "1    11 ",
        "      11",
        "      11",
        "     11 ",
        "    11  ",
        "        ",
        "        "
    ])

    # --- GEEKO'S SHADOW (16x8 = 2 tiles: 0x22..0x23, sprite palette 1: 1 dark brown) ---
    put_sprite(tiles, 0x22, [
        "................",
        "..111111111111..",
        ".11111111111111.",
        ".11111111111111.",
        "..111111111111..",
        "................",
        "................",
        "................"
    ])

    # --- FX: FIRE TRAILS & WARP PARTICLES (Tiles 0x20 - 0x21) ---
    # 0x20: BTTF Fire Trail
    tiles[0x20] = encode_tile([
        "  222   ",
        " 23332  ",
        "233*332 ",
        " 23332  ",
        "  222   ",
        " 22 22  ",
        "        ",
        "        "
    ])
    # 0x21: Crash Particle / Star
    tiles[0x21] = encode_tile([
        "   *    ",
        " * * *  ",
        "  ***   ",
        "******* ",
        "  ***   ",
        " * * *  ",
        "   *    ",
        "        "
    ])
    # --- ROOM FOES (16x16 = 4 tiles each; first drafts from concept-art/candidates, metasprites in src/sprites.h) ---
    # 0x40 tongue (src/boss.c, palette 3: 1 red, 2 orange): the middle of it, and its tip, drawn pointing right
    tiles[0x40] = encode_tile(["        ", "        ", "22222222", "11111111", "11111111", "22222222", "        ", "        "])
    tiles[0x41] = encode_tile(["        ", "        ", "22222   ", "111112  ", "111112  ", "22222   ", "        ", "        "])

    # 0x28 popup window (palette 2), 0x2C falling ceiling tile (palette 1), 0x30 malware padlock (palette 1),
    # 0x34 phishing hook (palette 3), 0x38 bot (palette 2)
    put_sprite(tiles, 0x28, [
        "................",
        "1111111111111111",
        "1222222222223131",
        "1111111111111111",
        "1333333333333331",
        "1331333333333331",
        "1331331111111331",
        "1331333333333331",
        "1331331111113331",
        "1333333333333331",
        "1331333311111131",
        "1333333312222131",
        "1333333311111131",
        "1333333333333331",
        "1111111111111111",
        "................"
    ])
    # falling ceiling tile: a white acoustic tile with holes, a crack and a broken corner; dust and chips fall off it
    put_sprite(tiles, 0x2C, [
        "....2....2......",
        ".11111111111....",
        ".133313333331...",
        ".1333133333311..",
        ".13133133133121.",
        ".13333133333321.",
        ".13333313333321.",
        ".13133111333121.",
        ".13333331333321.",
        ".13333333133321.",
        ".13133133133121.",
        ".12222222212221.",
        ".11111111111111.",
        "...2.......2....",
        ".......2........",
        "..2..........2.."
    ])
    put_sprite(tiles, 0x30, [
        "......3333......",
        ".....3....3.....",
        ".....3....3.....",
        ".....3....3.....",
        ".....3....3.....",
        ".....3....3.....",
        ".....3....3.....",
        "..111111111111..",
        "..112222222211..",
        "..121222222121..",
        "..123322223321..",
        "..122122221221..",
        "..122222222221..",
        "..122121212221..",
        "..122212121221..",
        "..111111111111.."
    ])
    put_sprite(tiles, 0x34, [
        "........3.......",
        "........3.......",
        "........3.......",
        "........3.......",
        "........3.......",
        "........3.......",
        "........3.......",
        "......3.3.......",
        "......233.......",
        ".....2..2.......",
        "....11111111111.",
        "....11333333331.",
        "....13133113311.",
        "....13311331131.",
        "....13333333331.",
        "....11111111111."
    ])
    put_sprite(tiles, 0x38, [
        "..333333333333..",
        "..333333333333..",
        "...1........1...",
        "....12222221....",
        ".....122221.....",
        "......1..1......",
        ".......22.......",
        ".......22.......",
        ".......22.......",
        "......1221......",
        ".....1.22.1.....",
        "....12222221....",
        "...1221221221...",
        "..122222222221..",
        "..333333333333..",
        "..333333333333.."
    ])

    return b''.join(tiles)

def main():
    out_path = sys.argv[1] if len(sys.argv) > 1 else "assets/graphics.chr"
    bg = make_bg_table()
    spr = make_spr_table()
    
    total = bg + spr
    assert len(total) == CHR_SIZE, f"Expected {CHR_SIZE} bytes, got {len(total)}"
    
    with open(out_path, "wb") as f:
        f.write(total)
        
    print(f"[OK] Generated {out_path} ({len(total)} bytes, 512 tiles).")

if __name__ == "__main__":
    main()
