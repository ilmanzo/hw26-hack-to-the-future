#ifndef PALETTES_H
#define PALETTES_H

// NES Color Palette Constants
#define C_BLACK        0x0f
#define C_DARK_GRAY    0x00
#define C_MED_GRAY     0x10
#define C_WHITE        0x30

#define C_CYBER_BLUE   0x02
#define C_ELECTRIC_BLU 0x1c
#define C_PURPLE       0x12

#define C_GEEKO_GREEN  0x29
#define C_DARK_GREEN   0x19
#define C_MCFLY_ORANGE 0x27
#define C_FIRE_YELLOW  0x28
#define C_FIRE_RED     0x16
#define C_DIRT_BROWN   0x17

// Background palette of the race: the colours of assets/street.txt, black behind all of them. Sub-palette
// numbers are the attribute values in street.txt; 0 is also the HUD text.
static const unsigned char bg_palette[16] = {
    C_BLACK, 0x2d, 0x3d, C_WHITE,                     // 0: road (dark and light grey), HUD text
    C_BLACK, 0x0c, 0x1c, 0x31,                        // 1: teal buildings, the sky (0x31)
    C_BLACK, 0x17, 0x27, 0x37,                        // 2: yellow buildings
    C_BLACK, 0x06, C_FIRE_RED, 0x26                   // 3: red buildings
};

// Room background palettes, one per era (1990, 2000, 2010, 2020). Sub-palette 0: brick (mortar, brick, highlight),
// the hack bar and the text; 1: terminals (dark blue, blue, green); 2: gate and laser (red, orange, green);
// 3: sparks and the sparking machine (dark grey, blue, white).
#define ROOM_PAL_1_3 \
    C_BLACK, C_CYBER_BLUE, C_PURPLE, 0x2a, \
    C_BLACK, C_FIRE_RED, C_MCFLY_ORANGE, 0x2a, \
    C_BLACK, C_DARK_GRAY, C_ELECTRIC_BLU, C_WHITE
static const unsigned char room_bg_palette[4][16] = {
    { C_BLACK, 0x06, C_FIRE_RED, C_WHITE, ROOM_PAL_1_3 },            // 1990: red brick
    { C_BLACK, C_DARK_GRAY, C_MED_GRAY, C_WHITE, ROOM_PAL_1_3 },     // 2000: steel grey
    { C_BLACK, C_ELECTRIC_BLU, 0x2c, C_WHITE, ROOM_PAL_1_3 },        // 2010: cyan
    { C_BLACK, 0x0a, 0x1a, 0x2a, ROOM_PAL_1_3 }                      // 2020: green
};

// Sprite Palette (4 sub-palettes of 4 colors each)
static const unsigned char spr_palette[16] = {
    C_BLACK, C_GEEKO_GREEN, C_DARK_GREEN, C_WHITE,    // 0: Geeko McFly (Light green, Dark green, White)
    C_BLACK, 0x08, C_MCFLY_ORANGE, C_WHITE,          // 1: Traffic cone (dark brown, orange, white)
    C_BLACK, C_ELECTRIC_BLU, C_PURPLE, C_WHITE,       // 2: Bugs / Cyber Drone
    C_BLACK, C_FIRE_RED, C_MCFLY_ORANGE, C_FIRE_YELLOW // 3: 88 MPH Fire Trail & FX
};

#endif // PALETTES_H
