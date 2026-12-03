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

// Background palettes of the race, one per era (1990, 2000, 2010, 2020): the same street picture
// (assets/street.txt) in other colours, black behind all of them. Sub-palette numbers are the attribute values
// in street.txt: 0 is the road and the HUD text (the same in every era: a dark grey road, so that Geeko stands out;
// light grey lane marks, white text); 1 is the sky (its third colour) and the buildings that are teal in 1990; 2 the
// yellow ones; 3 the red ones. Do not use $0D, $1D, $2D or $3D: neslib's brightness
// table changes them ($2D shows as $10).
#define RACE_PAL_ROAD C_BLACK, 0x00, 0x10, C_WHITE
static const unsigned char race_bg_palette[4][16] = {
    { RACE_PAL_ROAD, C_BLACK, 0x0c, 0x1c, 0x21, C_BLACK, 0x07, 0x17, 0x27, C_BLACK, 0x06, C_FIRE_RED, 0x26 },   // 1990: day
    { RACE_PAL_ROAD, C_BLACK, 0x01, 0x11, 0x26, C_BLACK, 0x07, 0x17, 0x27, C_BLACK, 0x02, 0x12, 0x22 },         // 2000: dusk
    { RACE_PAL_ROAD, C_BLACK, 0x0c, 0x1c, 0x2c, C_BLACK, 0x00, 0x10, 0x20, C_BLACK, 0x0c, 0x1c, 0x2c },         // 2010: overcast
    { RACE_PAL_ROAD, C_BLACK, 0x0a, 0x1a, 0x01, C_BLACK, 0x03, 0x13, 0x23, C_BLACK, 0x04, 0x14, 0x24 }          // 2020: night
};

// Room background palettes, one per era (1990, 2000, 2010, 2020) and the boss's (deep violet behind it). Sub-palette 0:
// brick (mortar, brick, highlight), the hack bar and the text; 1: the era's terminals (frame, waiting screen, hacked screen:
// green in every era); 2: gate and laser (red, orange, green); 3: sparks and the sparking machine (dark grey, blue, white;
// the boss's head). The boss has the terminals of 2020.
#define ROOM_PAL_2 \
    C_BLACK, C_FIRE_RED, C_MCFLY_ORANGE, 0x2a
#define ROOM_PAL_3 \
    C_BLACK, C_DARK_GRAY, C_ELECTRIC_BLU, C_WHITE
#define ROOM_PAL_2_3 ROOM_PAL_2, ROOM_PAL_3
#define TERM_GREEN 0x2a
static const unsigned char room_bg_palette[5][16] = {
    { C_BLACK, 0x06, C_FIRE_RED, C_WHITE, C_BLACK, 0x37, 0x11, TERM_GREEN, ROOM_PAL_2_3 },               // 1990: red brick, beige CRT
    { C_BLACK, C_DARK_GRAY, C_MED_GRAY, C_WHITE, C_BLACK, C_MED_GRAY, C_PURPLE, TERM_GREEN, ROOM_PAL_2_3 },   // 2000: steel grey, grey tower PC
    { C_BLACK, C_ELECTRIC_BLU, 0x2c, C_WHITE, C_BLACK, C_WHITE, 0x21, TERM_GREEN, ROOM_PAL_2_3 },       // 2010: cyan, white laptop
    { C_BLACK, 0x0a, 0x1a, 0x2a, C_BLACK, C_DARK_GRAY, 0x24, TERM_GREEN, ROOM_PAL_2_3 },                // 2020: green, glass screen
    { 0x03, 0x02, 0x13, C_WHITE, C_BLACK, C_DARK_GRAY, 0x24, TERM_GREEN, ROOM_PAL_2_3 }                 // boss: violet, with brick of dark blue and purple
};

// The shared screens, coloured after the Hack Week 26 artwork (concept-art/hw26/). The map is the blueprint: green
// lines on dark teal (sub-palette 0 is the text and the HUD; 1 and 2 are the map's nodes, as room_bg_palette[0]);
// sub-palette 3 is its yellow accent. The title's palette comes with its picture (assets/title.h).
#define HW_TEAL        0x0c
#define HW_LINE        0x2a
static const unsigned char screen_bg_palette[16] = {
    HW_TEAL, 0x06, C_FIRE_RED, HW_LINE,
    C_BLACK, 0x37, 0x11, TERM_GREEN,
    ROOM_PAL_2,
    HW_TEAL, C_BLACK, C_DARK_GRAY, C_FIRE_YELLOW
};

// The text screens (briefings, result card, credits): the same teal backdrop, but every sub-palette draws the font
// in another colour. The font's pixels are colour 3 of the sub-palette, so that entry is the line's ink: 0 green
// prose, 1 white values, 2 yellow headings, 3 orange warnings.
static const unsigned char text_bg_palette[16] = {
    HW_TEAL, 0x06, C_FIRE_RED, HW_LINE,
    HW_TEAL, C_BLACK, C_DARK_GRAY, C_WHITE,
    HW_TEAL, C_BLACK, C_DARK_GRAY, C_FIRE_YELLOW,
    HW_TEAL, C_BLACK, C_DARK_GRAY, C_MCFLY_ORANGE
};
#define TEXT_PROSE     0
#define TEXT_VALUE     1
#define TEXT_HEAD      2
#define TEXT_ALERT     3

// Sprite Palette (4 sub-palettes of 4 colors each). Two of them tell Geeko what to do at a glance: the ground
// hazards (bug, cone, the room's foes) are yellow and orange, the flying one (drone) is blue/cyan.
static const unsigned char spr_palette[16] = {
    C_BLACK, C_GEEKO_GREEN, C_DARK_GREEN, C_WHITE,    // 0: Geeko McFly (Light green, Dark green, White)
    C_BLACK, C_BLACK, C_ELECTRIC_BLU, C_WHITE,        // 1: Cyber Drone (black shading, cyan, white) and Geeko's shadow
    C_BLACK, 0x08, C_FIRE_YELLOW, C_WHITE,            // 2: Bug and the room's foes (dark brown outline, yellow, white)
    C_BLACK, C_FIRE_RED, C_MCFLY_ORANGE, C_WHITE          // 3: Traffic cone, the tongue, 88 MPH Fire Trail & FX (red, orange, white)
};

#endif // PALETTES_H
