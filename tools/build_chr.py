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

    # 0x90-0x93 terminal waiting (blue screen), 0x94-0x97 hacked (green screen, dark prompt);
    # 2x2 tiles, row-major (palette 1 of the room: 1 dark blue, 2 blue, 3 green)
    def terminal(fill):
        prompt = [(1, 2), (3, 4), (5, 6), (3, 4), (1, 2, 8, 9, 10)]   # a '>' and a '_'
        art = ["                ", "  111111111111  ", " 11" + fill * 10 + "11 "]
        for cols in prompt:
            line = [fill] * 12
            for c in cols:
                line[c] = '1'
            art.append(" 1" + ''.join(line) + "1 ")
        art += [" 11" + fill * 10 + "11 ", "  111111111111  ", "     111111     ", "    11111111    ",
                "   1111111111   ", "   1  1  1  1   ", "                ", "                "]
        assert len(art) == 16 and all(len(r) == 16 for r in art)
        return art
    put_sprite(tiles, 0x90, terminal('2'))
    put_sprite(tiles, 0x94, terminal('3'))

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
    # same height.
    GEEKO_RIDE, GEEKO_DUCK = pngart.poses(os.path.join(ROOT, 'assets', 'geeko.png'))
    put_sprite(tiles, 0x00, GEEKO_RIDE)     # riding: 0x00..0x03
    put_sprite(tiles, 0x04, GEEKO_DUCK)     # ducking, the body squashed onto the board: 0x04..0x07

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
    # 0x28 popup window (palette 2), 0x2C falling CRT (palette 1), 0x30 malware padlock (palette 1),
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
    put_sprite(tiles, 0x2C, [
        "...........1111.",
        "...........1221.",
        ".11111111111221.",
        ".12222222211111.",
        ".12111111211221.",
        ".12113331211111.",
        ".12131331211221.",
        ".12113331211221.",
        ".12133111211221.",
        ".12111111211331.",
        ".12222222211221.",
        ".11111111111221.",
        "....1111...1221.",
        "...222222..1111.",
        "..11111111.1111.",
        "................"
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
