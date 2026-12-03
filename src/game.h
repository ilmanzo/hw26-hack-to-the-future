#ifndef GAME_H
#define GAME_H

// Constants and types shared by more than one module.

#include "tuning.h"        // BUG_CYCLE_FRAMES, BUG_HOP_PX: bug_hop()

#define FP_ONE             0x100  // 1 px in 8.8 fixed point

// Screen and tile geometry.
#define TILE_SHIFT         3      // a tile is 8 px: x >> TILE_SHIFT is its column
#define TILE_PX            8
#define TILE_MASK          0xf8   // x & TILE_MASK is the left edge of the tile that holds x
#define SPRITE_PX          16     // Geeko and the foes are 2x2 tiles
#define NT_COLS            32     // one nametable
#define NT_ROWS            30
#define SCREEN_W           256
#define FRAMES_PER_S       60u
#define OAM_SPRITES        64
#define OAM_ENTRY_BYTES    4      // y, tile, attributes, x
#define OAM_Y              0
#define OAM_X              3
#define OAM_Y_HIDDEN       240    // a sprite at this y or below is not drawn
#define OAM_FLIP_H         0x40   // sprite attribute bit: mirrored left to right
#define BOSS_EPOCH         4      // eras 0-3 are the rooms of 1990-2020, era 4 is the boss room

#define GROUND_Y           155    // Geeko's start lane in the race (screen Y of the sprite's top, standing)
#define GEEKO_X            36     // Fixed horizontal screen position

// Axis-aligned collision box. Layout matches what nesdoug's check_collision() reads:
// the first four bytes of both arguments must be x, y, width, height.
struct Box {
    unsigned char x;
    unsigned char y;
    unsigned char width;
    unsigned char height;
};

// A triangle wave: 0 up to amp (at most 127) and back to 0 as phase runs 0..255. Foes use it to bob up and down.
static inline unsigned char tri_wave(unsigned char phase, unsigned char amp) {
    unsigned char p = phase < 128 ? phase : 255 - phase;
    return (unsigned char)(((unsigned int)p * amp) >> 7);
}

// The bug's hop, in the race and in the rooms: the first half of every BUG_CYCLE_FRAMES on the ground, then a
// parabola BUG_HOP_PX high. Returns how many px it is drawn above its row.
static inline unsigned char bug_hop(unsigned char phase) {
    unsigned char t = phase & (BUG_CYCLE_FRAMES - 1);

    if (t < BUG_CYCLE_FRAMES / 2) return 0;
    t -= BUG_CYCLE_FRAMES / 2;
    return (unsigned char)((unsigned int)t * (BUG_CYCLE_FRAMES / 2 - t) * BUG_HOP_PX /
                           (BUG_CYCLE_FRAMES / 2 * (BUG_CYCLE_FRAMES / 2) / 4));
}

#endif // GAME_H
